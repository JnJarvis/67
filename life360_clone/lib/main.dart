import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

void main() {
  runApp(const Life360CloneApp());
}

class Life360CloneApp extends StatelessWidget {
  const Life360CloneApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Two Person Circle',
      theme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF1F6B7A),
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF07111A),
        useMaterial3: true,
      ),
      home: const CircleDashboardPage(),
    );
  }
}

enum DashboardSection { overview, settings }

class CircleDashboardPage extends StatefulWidget {
  const CircleDashboardPage({super.key});

  @override
  State<CircleDashboardPage> createState() => _CircleDashboardPageState();
}

class _CircleDashboardPageState extends State<CircleDashboardPage> {
  final List<HouseholdMember> _members = [
    HouseholdMember(
      name: 'Ava',
      role: 'Driver',
      locationLabel: 'Near the office',
      battery: 92,
      speedMph: 28,
      distanceFromHome: 4.2,
      mapAlignment: const Alignment(-0.55, -0.25),
      driving: true,
      color: const Color(0xFF5CE1E6),
    ),
    HouseholdMember(
      name: 'Noah',
      role: 'Home base',
      locationLabel: 'At home base',
      battery: 67,
      speedMph: 0,
      distanceFromHome: 0,
      mapAlignment: const Alignment(0.48, 0.32),
      driving: false,
      color: const Color(0xFFFFB86B),
    ),
  ];

  late final TextEditingController _endpointController;
  late final TextEditingController _pairingController;
  late final TextEditingController _tokenController;
  Timer? _heartbeat;

  DashboardSection _section = DashboardSection.overview;
  bool _householdEnabled = true;
  bool _tripAlertsEnabled = true;
  bool _batterySaverEnabled = true;
  bool _precisionModeEnabled = true;
  bool _motionAwarenessEnabled = true;
  bool _wifiOnlyUploads = false;
  bool _syncing = false;
  bool _autoCheckInEnabled = true;
  double _geofenceRadiusMiles = 1.0;
  int _refreshIntervalMinutes = 5;
  String _relayMessage = 'Local demo mode';

  @override
  void initState() {
    super.initState();
    _endpointController = TextEditingController(text: 'http://127.0.0.1:8080');
    _pairingController = TextEditingController(text: 'two-person-demo');
    _tokenController = TextEditingController(text: 'demo-token');
    _heartbeat = Timer.periodic(const Duration(seconds: 8), (_) => _advanceSimulation());
  }

  @override
  void dispose() {
    _heartbeat?.cancel();
    _endpointController.dispose();
    _pairingController.dispose();
    _tokenController.dispose();
    super.dispose();
  }

  void _advanceSimulation() {
    if (!mounted) {
      return;
    }

    setState(() {
      for (final member in _members) {
        final batteryDrain = member.batterySaver || _batterySaverEnabled ? 0.18 : 0.42;
        member.battery = (member.battery - batteryDrain).clamp(5.0, 100.0).toDouble();
        member.lastUpdated = DateTime.now();

        if (member.driving) {
          member.speedMph = (member.speedMph + 0.8).clamp(18.0, 44.0).toDouble();
          member.distanceFromHome = (member.distanceFromHome + 0.12).clamp(0.0, 14.0).toDouble();
        } else {
          member.speedMph = 0;
        }
      }

      _relayMessage = 'Circle refreshed ${_formatClock(DateTime.now())}';
    });
  }

  Map<String, String> get _relayHeaders => {
        'Content-Type': 'application/json',
        'X-Pairing-Code': _pairingController.text.trim(),
        'X-Relay-Token': _tokenController.text.trim(),
      };

  Uri _stateUri() => Uri.parse(_endpointController.text.trim()).resolve('state');

  Map<String, Object?> _snapshot() {
    return {
      'householdEnabled': _householdEnabled,
      'tripAlertsEnabled': _tripAlertsEnabled,
      'batterySaverEnabled': _batterySaverEnabled,
      'precisionModeEnabled': _precisionModeEnabled,
      'motionAwarenessEnabled': _motionAwarenessEnabled,
      'wifiOnlyUploads': _wifiOnlyUploads,
      'autoCheckInEnabled': _autoCheckInEnabled,
      'geofenceRadiusMiles': _geofenceRadiusMiles,
      'refreshIntervalMinutes': _refreshIntervalMinutes,
      'members': _members.map((member) => member.toJson()).toList(),
    };
  }

  void _applySnapshot(Map<String, dynamic> payload) {
    setState(() {
      _householdEnabled = payload['householdEnabled'] as bool? ?? _householdEnabled;
      _tripAlertsEnabled = payload['tripAlertsEnabled'] as bool? ?? _tripAlertsEnabled;
      _batterySaverEnabled = payload['batterySaverEnabled'] as bool? ?? _batterySaverEnabled;
      _precisionModeEnabled = payload['precisionModeEnabled'] as bool? ?? _precisionModeEnabled;
      _motionAwarenessEnabled = payload['motionAwarenessEnabled'] as bool? ?? _motionAwarenessEnabled;
      _wifiOnlyUploads = payload['wifiOnlyUploads'] as bool? ?? _wifiOnlyUploads;
      _autoCheckInEnabled = payload['autoCheckInEnabled'] as bool? ?? _autoCheckInEnabled;
      _geofenceRadiusMiles = (payload['geofenceRadiusMiles'] as num?)?.toDouble() ?? _geofenceRadiusMiles;
      _refreshIntervalMinutes = (payload['refreshIntervalMinutes'] as num?)?.toInt() ?? _refreshIntervalMinutes;

      final memberPayloads = payload['members'] as List<dynamic>?;
      if (memberPayloads != null && memberPayloads.length == _members.length) {
        for (var index = 0; index < _members.length; index++) {
          _members[index].applyJson(memberPayloads[index] as Map<String, dynamic>);
        }
      }

      _relayMessage = 'Pulled remote state at ${_formatClock(DateTime.now())}';
    });
  }

  Future<void> _pushStateToRelay() async {
    final endpoint = _endpointController.text.trim();
    if (endpoint.isEmpty) {
      setState(() => _relayMessage = 'Set a relay endpoint first.');
      return;
    }

    setState(() {
      _syncing = true;
      _relayMessage = 'Pushing state to relay...';
    });

    try {
      final response = await http.post(
        _stateUri(),
        headers: _relayHeaders,
        body: jsonEncode(_snapshot()),
      );

      if (!mounted) {
        return;
      }

      setState(() {
        _relayMessage = response.statusCode >= 200 && response.statusCode < 300
            ? 'Relay updated successfully.'
            : 'Relay rejected the update (${response.statusCode}).';
      });
    } catch (error) {
      if (!mounted) {
        return;
      }

      setState(() => _relayMessage = 'Local mode only: $error');
    } finally {
      if (mounted) {
        setState(() => _syncing = false);
      }
    }
  }

  Future<void> _pullStateFromRelay() async {
    final endpoint = _endpointController.text.trim();
    if (endpoint.isEmpty) {
      setState(() => _relayMessage = 'Set a relay endpoint first.');
      return;
    }

    setState(() {
      _syncing = true;
      _relayMessage = 'Pulling state from relay...';
    });

    try {
      final response = await http.get(_stateUri(), headers: _relayHeaders);

      if (!mounted) {
        return;
      }

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        _applySnapshot(decoded);
      } else {
        setState(() => _relayMessage = 'Relay returned ${response.statusCode}.');
      }
    } catch (error) {
      if (!mounted) {
        return;
      }

      setState(() => _relayMessage = 'Pull failed: $error');
    } finally {
      if (mounted) {
        setState(() => _syncing = false);
      }
    }
  }

  void _setMemberDriving(int index, bool driving) {
    setState(() {
      _members[index].driving = driving;
      _members[index].speedMph = driving ? 24 : 0;
      _members[index].lastUpdated = DateTime.now();
    });
  }

  void _showRelayHint() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('If the relay needs a public URL, run it locally and expose it with ngrok.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF0C1B27), Color(0xFF061018), Color(0xFF040A0F)],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              _TopBar(
                members: _members,
                section: _section,
                onSectionChanged: (value) => setState(() => _section = value),
                onRelayHint: _showRelayHint,
                relayMessage: _relayMessage,
                syncing: _syncing,
              ),
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: _section == DashboardSection.overview
                      ? _OverviewSection(
                          key: const ValueKey('overview'),
                          members: _members,
                          householdEnabled: _householdEnabled,
                          tripAlertsEnabled: _tripAlertsEnabled,
                          batterySaverEnabled: _batterySaverEnabled,
                          refreshIntervalMinutes: _refreshIntervalMinutes,
                          geofenceRadiusMiles: _geofenceRadiusMiles,
                          onDriveToggle: _setMemberDriving,
                          onRefreshNow: _advanceSimulation,
                        )
                      : _SettingsSection(
                          key: const ValueKey('settings'),
                          householdEnabled: _householdEnabled,
                          tripAlertsEnabled: _tripAlertsEnabled,
                          batterySaverEnabled: _batterySaverEnabled,
                          precisionModeEnabled: _precisionModeEnabled,
                          motionAwarenessEnabled: _motionAwarenessEnabled,
                          wifiOnlyUploads: _wifiOnlyUploads,
                          autoCheckInEnabled: _autoCheckInEnabled,
                          geofenceRadiusMiles: _geofenceRadiusMiles,
                          refreshIntervalMinutes: _refreshIntervalMinutes,
                          endpointController: _endpointController,
                          pairingController: _pairingController,
                          tokenController: _tokenController,
                          syncing: _syncing,
                          onHouseholdChanged: (value) => setState(() => _householdEnabled = value),
                          onTripAlertsChanged: (value) => setState(() => _tripAlertsEnabled = value),
                          onBatterySaverChanged: (value) => setState(() => _batterySaverEnabled = value),
                          onPrecisionChanged: (value) => setState(() => _precisionModeEnabled = value),
                          onMotionAwarenessChanged: (value) => setState(() => _motionAwarenessEnabled = value),
                          onWifiOnlyChanged: (value) => setState(() => _wifiOnlyUploads = value),
                          onAutoCheckInChanged: (value) => setState(() => _autoCheckInEnabled = value),
                          onGeofenceChanged: (value) => setState(() => _geofenceRadiusMiles = value),
                          onRefreshChanged: (value) => setState(() => _refreshIntervalMinutes = value),
                          onPushState: _pushStateToRelay,
                          onPullState: _pullStateFromRelay,
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.members,
    required this.section,
    required this.onSectionChanged,
    required this.onRelayHint,
    required this.relayMessage,
    required this.syncing,
  });

  final List<HouseholdMember> members;
  final DashboardSection section;
  final ValueChanged<DashboardSection> onSectionChanged;
  final VoidCallback onRelayHint;
  final String relayMessage;
  final bool syncing;

  @override
  Widget build(BuildContext context) {
    final activeMembers = members.where((member) => member.sharing).length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Two-person circle',
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$activeMembers of 2 members live • $relayMessage',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.white70),
                    ),
                  ],
                ),
              ),
              IconButton.filledTonal(
                onPressed: onRelayHint,
                icon: syncing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.cloud_sync_outlined),
                tooltip: 'Relay help',
              ),
            ],
          ),
          const SizedBox(height: 14),
          SegmentedButton<DashboardSection>(
            segments: const [
              ButtonSegment(
                value: DashboardSection.overview,
                icon: Icon(Icons.location_on_outlined),
                label: Text('Overview'),
              ),
              ButtonSegment(
                value: DashboardSection.settings,
                icon: Icon(Icons.tune_outlined),
                label: Text('Settings'),
              ),
            ],
            selected: {section},
            onSelectionChanged: (selection) => onSectionChanged(selection.first),
          ),
        ],
      ),
    );
  }
}

class _OverviewSection extends StatelessWidget {
  const _OverviewSection({
    super.key,
    required this.members,
    required this.householdEnabled,
    required this.tripAlertsEnabled,
    required this.batterySaverEnabled,
    required this.refreshIntervalMinutes,
    required this.geofenceRadiusMiles,
    required this.onDriveToggle,
    required this.onRefreshNow,
  });

  final List<HouseholdMember> members;
  final bool householdEnabled;
  final bool tripAlertsEnabled;
  final bool batterySaverEnabled;
  final int refreshIntervalMinutes;
  final double geofenceRadiusMiles;
  final void Function(int index, bool driving) onDriveToggle;
  final VoidCallback onRefreshNow;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        _MapCard(members: members),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth > 760;
            final tiles = [
              _StatusTile(
                title: 'Household status',
                value: householdEnabled ? 'Active' : 'Paused',
                icon: householdEnabled ? Icons.shield_outlined : Icons.pause_circle_outline,
                accent: householdEnabled ? const Color(0xFF5CE1E6) : const Color(0xFFFFB86B),
              ),
              _StatusTile(
                title: 'Battery saver',
                value: batterySaverEnabled ? 'Tight' : 'Balanced',
                icon: Icons.battery_saver_outlined,
                accent: const Color(0xFF8CE99A),
              ),
              _StatusTile(
                title: 'Refresh',
                value: '$refreshIntervalMinutes min',
                icon: Icons.schedule_outlined,
                accent: const Color(0xFFF4C95D),
              ),
              _StatusTile(
                title: 'Fence radius',
                value: '${geofenceRadiusMiles.toStringAsFixed(1)} mi',
                icon: Icons.radar_outlined,
                accent: const Color(0xFFFF8FAB),
              ),
            ];

            return Wrap(
              spacing: 12,
              runSpacing: 12,
              children: tiles
                  .map(
                    (tile) => SizedBox(
                      width: isWide ? (constraints.maxWidth - 12) / 2 : constraints.maxWidth,
                      child: tile,
                    ),
                  )
                  .toList(),
            );
          },
        ),
        const SizedBox(height: 16),
        Text('Members', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        ...members.asMap().entries.map(
              (entry) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _MemberCard(
                  member: entry.value,
                  onDrivingChanged: (value) => onDriveToggle(entry.key, value),
                ),
              ),
            ),
        const SizedBox(height: 6),
        FilledButton.icon(
          onPressed: onRefreshNow,
          icon: const Icon(Icons.refresh),
          label: const Text('Refresh circle now'),
        ),
      ],
    );
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({
    super.key,
    required this.householdEnabled,
    required this.tripAlertsEnabled,
    required this.batterySaverEnabled,
    required this.precisionModeEnabled,
    required this.motionAwarenessEnabled,
    required this.wifiOnlyUploads,
    required this.autoCheckInEnabled,
    required this.geofenceRadiusMiles,
    required this.refreshIntervalMinutes,
    required this.endpointController,
    required this.pairingController,
    required this.tokenController,
    required this.syncing,
    required this.onHouseholdChanged,
    required this.onTripAlertsChanged,
    required this.onBatterySaverChanged,
    required this.onPrecisionChanged,
    required this.onMotionAwarenessChanged,
    required this.onWifiOnlyChanged,
    required this.onAutoCheckInChanged,
    required this.onGeofenceChanged,
    required this.onRefreshChanged,
    required this.onPushState,
    required this.onPullState,
  });

  final bool householdEnabled;
  final bool tripAlertsEnabled;
  final bool batterySaverEnabled;
  final bool precisionModeEnabled;
  final bool motionAwarenessEnabled;
  final bool wifiOnlyUploads;
  final bool autoCheckInEnabled;
  final double geofenceRadiusMiles;
  final int refreshIntervalMinutes;
  final TextEditingController endpointController;
  final TextEditingController pairingController;
  final TextEditingController tokenController;
  final bool syncing;
  final ValueChanged<bool> onHouseholdChanged;
  final ValueChanged<bool> onTripAlertsChanged;
  final ValueChanged<bool> onBatterySaverChanged;
  final ValueChanged<bool> onPrecisionChanged;
  final ValueChanged<bool> onMotionAwarenessChanged;
  final ValueChanged<bool> onWifiOnlyChanged;
  final ValueChanged<bool> onAutoCheckInChanged;
  final ValueChanged<double> onGeofenceChanged;
  final ValueChanged<int> onRefreshChanged;
  final VoidCallback onPushState;
  final VoidCallback onPullState;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        _SectionCard(
          title: 'Basic settings',
          subtitle: 'Controls that keep the circle simple and visible.',
          child: Column(
            children: [
              SwitchListTile.adaptive(
                value: householdEnabled,
                onChanged: onHouseholdChanged,
                title: const Text('Household active'),
                subtitle: const Text('Pause all movement and status updates.'),
              ),
              SwitchListTile.adaptive(
                value: tripAlertsEnabled,
                onChanged: onTripAlertsChanged,
                title: const Text('Trip alerts'),
                subtitle: const Text('Highlight when a member starts driving.'),
              ),
              SwitchListTile.adaptive(
                value: autoCheckInEnabled,
                onChanged: onAutoCheckInChanged,
                title: const Text('Auto check-in'),
                subtitle: const Text('Mark a member as safely arrived after a stop.'),
              ),
              _LabeledSlider(
                label: 'Geofence radius',
                valueLabel: '${geofenceRadiusMiles.toStringAsFixed(1)} mi',
                value: geofenceRadiusMiles,
                min: 0.5,
                max: 5,
                divisions: 9,
                onChanged: onGeofenceChanged,
              ),
              _LabeledSlider(
                label: 'Refresh interval',
                valueLabel: '$refreshIntervalMinutes minutes',
                value: refreshIntervalMinutes.toDouble(),
                min: 1,
                max: 15,
                divisions: 14,
                onChanged: (value) => onRefreshChanged(value.round()),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _SectionCard(
          title: 'Advanced settings',
          subtitle: 'Battery-saving and relay controls for a remote sync setup.',
          child: Column(
            children: [
              SwitchListTile.adaptive(
                value: batterySaverEnabled,
                onChanged: onBatterySaverChanged,
                title: const Text('Battery saver mode'),
                subtitle: const Text('Reduce background updates and map precision.'),
              ),
              SwitchListTile.adaptive(
                value: precisionModeEnabled,
                onChanged: onPrecisionChanged,
                title: const Text('Precision location'),
                subtitle: const Text('Favor accuracy over aggressive battery savings.'),
              ),
              SwitchListTile.adaptive(
                value: motionAwarenessEnabled,
                onChanged: onMotionAwarenessChanged,
                title: const Text('Motion awareness'),
                subtitle: const Text('Adapt refresh speed when movement changes.'),
              ),
              SwitchListTile.adaptive(
                value: wifiOnlyUploads,
                onChanged: onWifiOnlyChanged,
                title: const Text('Wi-Fi only uploads'),
                subtitle: const Text('Avoid mobile data when pushing to the relay.'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: endpointController,
                decoration: const InputDecoration(
                  labelText: 'Relay endpoint',
                  hintText: 'https://your-ngrok-url.ngrok-free.app',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: pairingController,
                decoration: const InputDecoration(labelText: 'Pairing code'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: tokenController,
                decoration: const InputDecoration(labelText: 'Relay token'),
                obscureText: true,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: syncing ? null : onPushState,
                      icon: const Icon(Icons.upload_outlined),
                      label: const Text('Push state'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: syncing ? null : onPullState,
                      icon: const Icon(Icons.download_outlined),
                      label: const Text('Pull state'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'If the relay needs a public URL, run it locally and expose it with ngrok.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.white70),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.subtitle, required this.child});

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF11202E).withOpacity(0.94),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withOpacity(0.07)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(subtitle, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.white70)),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}

class _StatusTile extends StatelessWidget {
  const _StatusTile({required this.title, required this.value, required this.icon, required this.accent});

  final String title;
  final String value;
  final IconData icon;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF111E2B).withOpacity(0.94),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: accent.withOpacity(0.18)),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: accent.withOpacity(0.16),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: Colors.white70)),
                const SizedBox(height: 4),
                Text(value, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MemberCard extends StatelessWidget {
  const _MemberCard({required this.member, required this.onDrivingChanged});

  final HouseholdMember member;
  final ValueChanged<bool> onDrivingChanged;

  @override
  Widget build(BuildContext context) {
    final minutesSinceUpdate = DateTime.now().difference(member.lastUpdated).inMinutes;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF11202E).withOpacity(0.92),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: member.color.withOpacity(0.18)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: member.color.withOpacity(0.16),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Center(
                  child: Text(
                    member.name.substring(0, 1),
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(color: member.color, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(member.name, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(member.role, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.white70)),
                  ],
                ),
              ),
              Switch.adaptive(value: member.driving, onChanged: onDrivingChanged),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _MiniMetric(label: 'Battery', value: '${member.battery.toStringAsFixed(0)}%', icon: Icons.battery_full_outlined),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MiniMetric(label: 'Speed', value: '${member.speedMph.toStringAsFixed(0)} mph', icon: Icons.speed_outlined),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _MiniMetric(label: 'Updated', value: minutesSinceUpdate == 0 ? 'Now' : '$minutesSinceUpdate m', icon: Icons.timelapse_outlined),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(member.locationLabel, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.white70)),
          ),
        ],
      ),
    );
  }
}

class _MiniMetric extends StatelessWidget {
  const _MiniMetric({required this.label, required this.value, required this.icon});

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: Colors.white70),
          const SizedBox(height: 10),
          Text(label, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: Colors.white54)),
          const SizedBox(height: 2),
          Text(value, style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

class _LabeledSlider extends StatelessWidget {
  const _LabeledSlider({
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
  });

  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(label, style: Theme.of(context).textTheme.bodyMedium)),
              Text(valueLabel, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.white70)),
            ],
          ),
          Slider(value: value, min: min, max: max, divisions: divisions, onChanged: onChanged),
        ],
      ),
    );
  }
}

class _MapCard extends StatelessWidget {
  const _MapCard({required this.members});

  final List<HouseholdMember> members;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 360,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(30),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF173140), Color(0xFF0E1E28), Color(0xFF091017)],
        ),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(30),
        child: Stack(
          children: [
            Positioned.fill(child: CustomPaint(painter: _BackdropPainter())),
            Positioned(
              left: 20,
              right: 20,
              top: 18,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _Pill(text: 'Live household map', color: const Color(0xFF5CE1E6)),
                  _Pill(text: '2 users only', color: const Color(0xFFFFB86B)),
                ],
              ),
            ),
            Align(
              alignment: Alignment.center,
              child: Container(
                width: 210,
                height: 210,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withOpacity(0.03),
                  border: Border.all(color: Colors.white.withOpacity(0.08), width: 1.2),
                ),
              ),
            ),
            for (final member in members)
              Align(
                alignment: member.mapAlignment,
                child: _MapMarker(member: member),
              ),
            Positioned(
              left: 20,
              right: 20,
              bottom: 18,
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFF10202C).withOpacity(0.92),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white.withOpacity(0.08)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Battery saver and relay sync are both available in settings.',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Colors.white70),
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Icon(Icons.shield_outlined, color: Color(0xFF8CE99A)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BackdropPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = Colors.white.withOpacity(0.05)
      ..strokeWidth = 1;

    for (var x = 0.0; x <= size.width; x += 36) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }

    for (var y = 0.0; y <= size.height; y += 36) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final roadPaint = Paint()
      ..color = const Color(0xFF8CE99A).withOpacity(0.12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 18
      ..strokeCap = StrokeCap.round;

    final roadPath = Path()
      ..moveTo(size.width * 0.14, size.height * 0.76)
      ..quadraticBezierTo(size.width * 0.4, size.height * 0.48, size.width * 0.72, size.height * 0.52)
      ..quadraticBezierTo(size.width * 0.84, size.height * 0.54, size.width * 0.92, size.height * 0.34);

    canvas.drawPath(roadPath, roadPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _MapMarker extends StatelessWidget {
  const _MapMarker({required this.member});

  final HouseholdMember member;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: member.color.withOpacity(0.18),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: member.color.withOpacity(0.35)),
          ),
          child: Column(
            children: [
              Text(member.name, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(member.locationLabel, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.white70)),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Container(
          width: 16,
          height: 16,
          decoration: BoxDecoration(
            color: member.color,
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: member.color.withOpacity(0.55), blurRadius: 18, spreadRadius: 4)],
          ),
        ),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Text(text, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: color)),
    );
  }
}

class HouseholdMember {
  HouseholdMember({
    required this.name,
    required this.role,
    required this.locationLabel,
    required this.battery,
    required this.speedMph,
    required this.distanceFromHome,
    required this.mapAlignment,
    required this.driving,
    required this.color,
  }) : lastUpdated = DateTime.now();

  final String name;
  final String role;
  String locationLabel;
  double battery;
  double speedMph;
  double distanceFromHome;
  Alignment mapAlignment;
  bool driving;
  final Color color;
  DateTime lastUpdated;
  bool sharing = true;
  bool batterySaver = false;

  Map<String, Object?> toJson() => {
        'name': name,
        'role': role,
        'locationLabel': locationLabel,
        'battery': battery,
        'speedMph': speedMph,
        'distanceFromHome': distanceFromHome,
        'mapAlignmentX': mapAlignment.x,
        'mapAlignmentY': mapAlignment.y,
        'driving': driving,
        'sharing': sharing,
        'batterySaver': batterySaver,
        'lastUpdated': lastUpdated.toIso8601String(),
      };

  void applyJson(Map<String, dynamic> payload) {
    locationLabel = payload['locationLabel'] as String? ?? locationLabel;
    battery = (payload['battery'] as num?)?.toDouble() ?? battery;
    speedMph = (payload['speedMph'] as num?)?.toDouble() ?? speedMph;
    distanceFromHome = (payload['distanceFromHome'] as num?)?.toDouble() ?? distanceFromHome;

    final alignmentX = (payload['mapAlignmentX'] as num?)?.toDouble();
    final alignmentY = (payload['mapAlignmentY'] as num?)?.toDouble();
    if (alignmentX != null && alignmentY != null) {
      mapAlignment = Alignment(alignmentX, alignmentY);
    }

    driving = payload['driving'] as bool? ?? driving;
    sharing = payload['sharing'] as bool? ?? sharing;
    batterySaver = payload['batterySaver'] as bool? ?? batterySaver;

    final timestamp = payload['lastUpdated'] as String?;
    if (timestamp != null) {
      lastUpdated = DateTime.tryParse(timestamp) ?? lastUpdated;
    }
  }
}

String _formatClock(DateTime value) {
  final hour = value.hour % 12 == 0 ? 12 : value.hour % 12;
  final minute = value.minute.toString().padLeft(2, '0');
  final period = value.hour >= 12 ? 'PM' : 'AM';
  return '$hour:$minute $period';
}