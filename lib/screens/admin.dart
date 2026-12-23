import 'package:flutter/material.dart';

import '../data/demo_store.dart';
import '../widgets/common.dart';

// A deliberately isolated preview of role-based navigation, not security.
class AdminLogin extends StatefulWidget {
  const AdminLogin({super.key, required this.store});
  final DemoStore store;
  @override
  State<AdminLogin> createState() => _AdminLoginState();
}

class _AdminLoginState extends State<AdminLogin> {
  final email = TextEditingController(), password = TextEditingController();
  final form = GlobalKey<FormState>();
  bool obscure = true;
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  void enter() {
    if (!form.currentState!.validate()) return;
    if (email.text.trim().toLowerCase() != 'admin@tripmate.demo' ||
        password.text != 'TripMateDemo123') {
      toast(context, 'Use the displayed demonstration credentials.');
      return;
    }
    Navigator.of(context).pushReplacement<void, void>(
      MaterialPageRoute(builder: (_) => AdminDashboard(store: widget.store)),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Administrator access')),
    body: Form(
      key: form,
      child: PageBody(
        children: [
          ForestBanner(
            padding: const EdgeInsets.all(19),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.admin_panel_settings_outlined,
                  color: Color(0xFFB6E5D8),
                  size: 45,
                ),
                SizedBox(height: 16),
                Text(
                  'Admin workspace',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'Manage the public catalogue and demo accounts.',
                  style: TextStyle(color: Color(0xFFC4DFD9)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const DemoNote(
            'Demo role only — not a secure authentication system. Admin: admin@tripmate.demo / TripMateDemo123',
          ),
          const SizedBox(height: 16),
          TextFormField(
            controller: email,
            validator: requiredText,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'Admin email',
              prefixIcon: Icon(Icons.admin_panel_settings_outlined),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: password,
            validator: requiredText,
            obscureText: obscure,
            decoration: InputDecoration(
              labelText: 'Demo password',
              prefixIcon: const Icon(Icons.lock_outline),
              suffixIcon: IconButton(
                tooltip: 'Show or hide password',
                onPressed: () => setState(() => obscure = !obscure),
                icon: Icon(
                  obscure
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: enter,
            child: const Text('Open admin dashboard'),
          ),
          TextButton(
            onPressed: () {
              email.text = 'admin@tripmate.demo';
              password.text = 'TripMateDemo123';
            },
            child: const Text('Fill demonstration credentials'),
          ),
        ],
      ),
    ),
  );
}

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key, required this.store});
  final DemoStore store;
  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  final scaffold = GlobalKey<ScaffoldState>();
  int section = 0;
  final names = ['Overview', 'Users', 'Destinations', 'Feedback', 'Settings'];
  final icons = [
    Icons.dashboard_outlined,
    Icons.people_outline,
    Icons.travel_explore,
    Icons.flag_outlined,
    Icons.settings_outlined,
  ];
  final users = ['Taha', 'Abdullah', 'Mahad', 'Sara'];
  final suspended = <String>{};
  final feedback = [
    'Destination image needs updating',
    'Add more cities to Explore',
  ];
  final resolved = <String>{};
  void choose(int i) {
    Navigator.pop(context);
    setState(() => section = i);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.store,
    builder: (context, _) => Scaffold(
      key: scaffold,
      appBar: AppBar(
        title: Text('Admin · ${names[section]}'),
        leading: IconButton(
          tooltip: 'Admin menu',
          onPressed: () => scaffold.currentState?.openDrawer(),
          icon: const Icon(Icons.menu),
        ),
        actions: [
          IconButton(
            tooltip: 'Toggle admin theme',
            onPressed: () => widget.store.setDarkMode(!widget.store.darkMode),
            icon: Icon(
              widget.store.darkMode
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
            ),
          ),
          IconButton(
            tooltip: 'Exit admin',
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      drawer: Drawer(
        child: SafeArea(
          child: Column(
            children: [
              const DrawerHeader(
                child: Row(
                  children: [
                    BrandMark(size: 56),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'TripMate\nAdmin console',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              for (var i = 0; i < names.length; i++)
                ListTile(
                  selected: section == i,
                  leading: Icon(icons[i]),
                  title: Text(names[i]),
                  onTap: () => choose(i),
                ),
              const Spacer(),
              ListTile(
                leading: const Icon(Icons.logout),
                title: const Text('Back to traveller login'),
                onTap: () {
                  Navigator.pop(context);
                  Navigator.pop(context);
                },
              ),
            ],
          ),
        ),
      ),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        child: PageBody(key: ValueKey(section), children: _content(context)),
      ),
    ),
  );
  List<Widget> _content(BuildContext context) {
    final s = widget.store;
    if (section == 1) {
      return [
        const PageIntro(
          'Demo users',
          'Review sample account status. No real accounts are modified.',
        ),
        for (final name in users) ...[
          Panel(
            child: Row(
              children: [
                const IconTile(Icons.person_outline),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Text(suspended.contains(name) ? 'Suspended' : 'Active'),
                    ],
                  ),
                ),
                Switch(
                  value: !suspended.contains(name),
                  onChanged: (v) => setState(
                    () => v ? suspended.remove(name) : suspended.add(name),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 9),
        ],
      ];
    }
    if (section == 2) {
      return [
        const PageIntro(
          'Destination catalogue',
          'Choose which places appear in traveller Explore.',
        ),
        for (final d in destinations) ...[
          Panel(
            child: Row(
              children: [
                const IconTile(Icons.place_outlined),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    d.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                Switch(
                  value: !s.hiddenDestinations.contains(d.name),
                  onChanged: (v) {
                    if (v) {
                      s.hiddenDestinations.remove(d.name);
                    } else {
                      s.hiddenDestinations.add(d.name);
                    }
                    s.refresh();
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 9),
        ],
      ];
    }
    if (section == 3) {
      return [
        const PageIntro(
          'Feedback inbox',
          'Manage illustrative requests from travellers.',
        ),
        for (final item in feedback) ...[
          Panel(
            child: Row(
              children: [
                const IconTile(Icons.flag_outlined),
                const SizedBox(width: 12),
                Expanded(child: Text(item)),
                Checkbox(
                  value: resolved.contains(item),
                  onChanged: (v) => setState(() {
                    if (v == true) {
                      resolved.add(item);
                    } else {
                      resolved.remove(item);
                    }
                  }),
                ),
              ],
            ),
          ),
          const SizedBox(height: 9),
        ],
      ];
    }
    if (section == 4) {
      return [
        const PageIntro(
          'Console settings',
          'Preferences for this local session.',
        ),
        Panel(
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Dark appearance'),
            secondary: const Icon(Icons.dark_mode_outlined),
            value: s.darkMode,
            onChanged: s.setDarkMode,
          ),
        ),
        const SizedBox(height: 10),
        const DemoNote(
          'Production role checks must be enforced by Supabase policies, not by a client-side button or password. The demo console does not read personal expenses.',
        ),
      ];
    }
    return [
      ForestBanner(
        padding: const EdgeInsets.all(18),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.shield_outlined, color: Color(0xFFB6E5D8), size: 32),
            SizedBox(height: 9),
            Text(
              'Welcome, administrator',
              style: TextStyle(
                color: Colors.white,
                fontSize: 23,
                fontWeight: FontWeight.w800,
              ),
            ),
            SizedBox(height: 5),
            Text(
              'Local console • catalogue & account overview',
              style: TextStyle(color: Color(0xFFC4DFD9), fontSize: 12),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      LayoutBuilder(
        builder: (context, c) => Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final stat in [
              (
                Icons.people_outline,
                'Active demo users',
                '${users.length - suspended.length}',
              ),
              (Icons.luggage_outlined, 'Sample trips', '${s.trips.length}'),
              (
                Icons.map_outlined,
                'Visible destinations',
                '${destinations.length - s.hiddenDestinations.length}',
              ),
              (
                Icons.flag_outlined,
                'Open feedback',
                '${feedback.length - resolved.length}',
              ),
            ])
              SizedBox(
                width: (c.maxWidth - 10) / 2,
                child: Panel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      IconTile(stat.$1),
                      const SizedBox(height: 12),
                      Text(
                        stat.$3,
                        style: const TextStyle(
                          fontSize: 29,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(stat.$2, style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
      const SectionTitle('Manage TripMate'),
      for (var i = 1; i < names.length; i++) ...[
        InfoRow(
          icon: icons[i],
          title: names[i],
          subtitle: 'Open ${names[i].toLowerCase()}',
          onTap: () {
            setState(() => section = i);
          },
        ),
        const SizedBox(height: 9),
      ],
    ];
  }
}
