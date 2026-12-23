import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data/demo_store.dart';
import '../models/travel.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';

class TripForm extends StatefulWidget {
  const TripForm({super.key, required this.store, this.trip, this.destination});
  final DemoStore store;
  final Trip? trip;
  final Destination? destination;
  @override
  State<TripForm> createState() => _TripFormState();
}

class _TripFormState extends State<TripForm> {
  final _key = GlobalKey<FormState>();
  late final TextEditingController title, budget, companions;
  late Destination destination;
  late bool group;
  late String purpose;
  int travellerCount = 2;
  int step = 0;
  bool get editing => widget.trip != null;
  static const steps = [
    'Destination & dates',
    'Travellers & purpose',
    'Name & budget',
    'Review your trip',
  ];
  static const purposes = [
    'Adventure',
    'Leisure',
    'Family',
    'Business',
    'Other',
  ];
  late DateTime start, end;
  @override
  void initState() {
    super.initState();
    final t = widget.trip;
    destination = t?.destination ?? widget.destination ?? destinations.first;
    group = t?.group ?? false;
    purpose = t?.purpose ?? 'Adventure';
    travellerCount = t?.members.length ?? 2;
    start = t?.start ?? dayOnly(DateTime.now().add(const Duration(days: 1)));
    end = t?.end ?? start.add(const Duration(days: 2));
    title = TextEditingController(
      text:
          t?.title ??
          (widget.destination == null ? '' : '${destination.name} getaway'),
    );
    budget = TextEditingController(
      text: t == null ? '' : amountInput(t.budget),
    );
    companions = TextEditingController();
  }

  @override
  void dispose() {
    title.dispose();
    budget.dispose();
    companions.dispose();
    super.dispose();
  }

  bool datesValid() {
    if (end.isBefore(start)) {
      toast(context, 'End date must be after the start date.');
      return false;
    }
    if (dayOnly(end).difference(dayOnly(start)).inDays >= 366) {
      toast(context, 'Choose a trip of no more than 366 calendar days.');
      return false;
    }
    return true;
  }

  bool detailsValid() {
    final amount = parseMoney(budget.text);
    if (title.text.trim().isEmpty || amount == null || amount <= 0) {
      toast(context, 'Enter a trip name and a positive budget.');
      return false;
    }
    if (!editing && group && widget.store.isDemo) {
      final entered = companions.text
          .split(',')
          .map((v) => v.trim().toLowerCase())
          .where((v) => v.isNotEmpty && v != widget.store.name.toLowerCase())
          .toSet();
      if (entered.length >= travellerCount) {
        toast(
          context,
          'Increase the traveller count to include all named companions.',
        );
        return false;
      }
    }
    return true;
  }

  void advance() {
    if (!_key.currentState!.validate()) return;
    if (step == 0 && !datesValid()) return;
    if (step == 2 && !detailsValid()) return;
    FocusScope.of(context).unfocus();
    if (step == 3) {
      save();
      return;
    }
    setState(() => step++);
  }

  void save() {
    if (!_key.currentState!.validate() || !datesValid() || !detailsValid()) {
      return;
    }
    final old = widget.trip;
    if (!widget.store.isDemo &&
        old != null &&
        (!widget.store.trips.contains(old) || old.myRole != 'owner')) {
      toast(
        context,
        'Only the organizer of an available trip can change these details.',
      );
      return;
    }
    if (old != null &&
        old.activities.any(
          (a) =>
              dayOnly(a.date).isBefore(dayOnly(start)) ||
              dayOnly(a.date).isAfter(dayOnly(end)),
        )) {
      toast(context, 'Adjust your itinerary before shortening this trip.');
      return;
    }
    final t =
        old ??
        Trip(
          id: widget.store.id(),
          title: title.text.trim(),
          destination: destination,
          start: start,
          end: end,
          budget: parseMoney(budget.text)!,
          group: group,
          members: [Member('me', widget.store.name)],
        );
    t.title = title.text.trim();
    t.destination = destination;
    t.start = start;
    t.end = end;
    t.budget = parseMoney(budget.text)!;
    t.group = group;
    t.purpose = purpose;
    if (old == null && group && widget.store.isDemo) {
      final names = companions.text
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      final unique = <String>{widget.store.name.toLowerCase()};
      for (final n in names) {
        if (unique.add(n.toLowerCase())) {
          t.members.add(Member(widget.store.id(), n));
        }
      }
      while (t.members.length < travellerCount) {
        var n = 'Traveller ${t.members.length + 1}';
        while (!unique.add(n.toLowerCase())) {
          n = '$n (guest)';
        }
        t.members.add(Member(widget.store.id(), n));
      }
    }
    widget.store.saveTrip(t);
    HapticFeedback.lightImpact();
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context, t);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          old == null
              ? 'Trip created! Your adventure starts here.'
              : 'Trip updated.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(editing ? 'Edit trip' : 'Create a trip'),
      leading: !editing && step > 0
          ? IconButton(
              tooltip: 'Previous step',
              onPressed: () => setState(() => step--),
              icon: const Icon(Icons.arrow_back),
            )
          : null,
    ),
    body: Form(
      key: _key,
      child: PageBody(
        key: ValueKey(step),
        children: [
          if (!editing) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    'STEP ${step + 1} OF 4',
                    style: TextStyle(
                      color: Palette.accent(context),
                      fontWeight: FontWeight.w800,
                      fontSize: 11,
                      letterSpacing: 1,
                    ),
                  ),
                ),
                Flexible(
                  child: Text(
                    steps[step],
                    textAlign: TextAlign.end,
                    style: TextStyle(
                      fontSize: 11,
                      color: Palette.subtle(context),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (var i = 0; i < 4; i++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(right: 5),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        height: 5,
                        decoration: BoxDecoration(
                          color: i <= step
                              ? Palette.accent(context)
                              : Theme.of(context).colorScheme.outlineVariant,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 15),
          ],
          if (editing || step == 0) ...[
            ScenicHeader(
              store: widget.store,
              destination: destination,
              height: 155,
              rounded: true,
            ),
            PageIntro(
              editing ? 'Edit your trip' : 'Where to?',
              editing
                  ? 'Update your journey.'
                  : 'Choose your destination and travel dates.',
            ),
            DropdownButtonFormField<Destination>(
              key: ValueKey(destination.asset),
              initialValue: destination,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Destination',
                prefixIcon: Icon(Icons.place_outlined),
              ),
              items: [
                for (final d in [
                  destination,
                  ...destinations.where(
                    (d) =>
                        d.asset != destination.asset &&
                        !widget.store.hiddenDestinations.contains(d.name),
                  ),
                ])
                  DropdownMenuItem(
                    value: d,
                    child: Text(d.name, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => destination = v);
              },
            ),
            const SizedBox(height: 12),
            Panel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const IconTile(Icons.calendar_month_outlined, size: 36),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Travel dates',
                              style: TextStyle(
                                fontSize: 11,
                                color: Palette.subtle(context),
                              ),
                            ),
                            Text(
                              '${shortDate(start)} – ${dateLabel(end)}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 9),
                  DateField(
                    label: 'Start',
                    value: start,
                    onChanged: (d) => setState(() {
                      start = d;
                      if (end.isBefore(d)) end = d;
                    }),
                  ),
                  const SizedBox(height: 6),
                  DateField(
                    label: 'End',
                    value: end,
                    first: start,
                    onChanged: (d) => setState(() => end = d),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (editing || step == 1) ...[
            const PageIntro(
              'Who is going?',
              'Travel solo or make memories with your companions.',
            ),
            Row(
              children: [
                Expanded(
                  child: _type(
                    false,
                    Icons.person_outline_rounded,
                    'Solo',
                    'Just me',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _type(
                    true,
                    Icons.groups_rounded,
                    'Group',
                    'With others',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (group && !editing && widget.store.isDemo)
              Panel(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                child: Row(
                  children: [
                    const IconTile(Icons.groups_outlined, size: 36),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Travellers',
                            style: TextStyle(
                              fontSize: 11,
                              color: Palette.subtle(context),
                            ),
                          ),
                          Text(
                            '$travellerCount people',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Remove traveller',
                      onPressed: travellerCount <= 2
                          ? null
                          : () => setState(() => travellerCount--),
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                    IconButton(
                      tooltip: 'Add traveller',
                      onPressed: travellerCount >= 12
                          ? null
                          : () => setState(() => travellerCount++),
                      icon: const Icon(Icons.add_circle_outline),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 9),
            if (group && !widget.store.isDemo)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text(
                  'Create the trip first, then invite friends using the email on their TripMate account. Only accepted invitations add members.',
                ),
              ),
            DropdownButtonFormField<String>(
              initialValue: purpose,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Trip purpose',
                prefixIcon: Icon(Icons.terrain_outlined),
              ),
              items: purposes
                  .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => purpose = v);
              },
            ),
            const SizedBox(height: 12),
          ],
          if (editing || step == 2) ...[
            const PageIntro(
              'Make it yours',
              'Name your trip and set a realistic budget.',
            ),
            TextFormField(
              key: const ValueKey('trip_title'),
              controller: title,
              decoration: const InputDecoration(
                labelText: 'Trip name',
                prefixIcon: Icon(Icons.luggage_outlined),
              ),
              validator: requiredText,
              maxLength: 60,
            ),
            const SizedBox(height: 8),
            TextFormField(
              key: const ValueKey('trip_budget'),
              controller: budget,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: group
                    ? 'Shared budget (PKR)'
                    : 'Personal budget (PKR)',
                prefixIcon: const Icon(Icons.account_balance_wallet_outlined),
              ),
              validator: (v) {
                final n = parseMoney(v ?? '');
                return n == null || n <= 0
                    ? 'Enter a positive budget (up to 2 decimals)'
                    : null;
              },
            ),
            if (group && !editing && widget.store.isDemo) ...[
              const SectionTitle('Travel companions'),
              TextFormField(
                controller: companions,
                decoration: const InputDecoration(
                  labelText: 'Names, separated by commas',
                  hintText: 'Abdullah, Mahad',
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Optional names. Remaining travellers get editable demo names; no invitations are sent.',
                style: TextStyle(fontSize: 12),
              ),
            ],
            const SizedBox(height: 12),
          ],
          if (!editing && step == 3) ...[
            const PageIntro(
              'Ready to go?',
              'Review your details before creating the trip.',
            ),
            ForestBanner(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title.text.trim(),
                    style: editorialTitle(
                      context,
                      size: 27,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    destination.name,
                    style: const TextStyle(color: Colors.white70),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    money(parseMoney(budget.text) ?? 0),
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            InfoRow(
              icon: Icons.calendar_month_outlined,
              title: 'Travel dates',
              subtitle: '${dateLabel(start)} – ${dateLabel(end)}',
              onTap: () => setState(() => step = 0),
            ),
            const SizedBox(height: 7),
            InfoRow(
              icon: Icons.groups_outlined,
              title: group
                  ? (widget.store.isDemo
                        ? '$travellerCount travellers'
                        : 'Group trip · invite friends next')
                  : 'Solo trip',
              subtitle: purpose,
              onTap: () => setState(() => step = 1),
            ),
            const SizedBox(height: 7),
            InfoRow(
              icon: Icons.edit_outlined,
              title: 'Trip details',
              subtitle: 'Edit name, budget or companions',
              onTap: () => setState(() => step = 2),
            ),
            const SizedBox(height: 12),
          ],
          if (!editing && step > 0)
            OutlinedButton(
              onPressed: () => setState(() => step--),
              child: const Text('Back'),
            ),
          const SizedBox(height: 8),
          FilledButton.icon(
            key: const ValueKey('trip_step_next'),
            onPressed: editing ? save : advance,
            icon: Icon(
              editing || step == 3
                  ? Icons.check_rounded
                  : Icons.arrow_forward_rounded,
            ),
            label: Text(
              editing
                  ? 'Save changes'
                  : step == 3
                  ? 'Create Trip'
                  : 'Continue',
            ),
          ),
        ],
      ),
    ),
  );
  Widget _type(bool value, IconData icon, String label, String sub) => Panel(
    onTap: widget.trip != null ? null : () => setState(() => group = value),
    color: group == value
        ? Theme.of(context).colorScheme.primaryContainer
        : Palette.surface(context),
    child: Row(
      children: [
        Icon(icon, color: Palette.accent(context), size: 23),
        const SizedBox(width: 7),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
              Text(sub, style: const TextStyle(fontSize: 11)),
            ],
          ),
        ),
        Icon(
          group == value ? Icons.check_circle : Icons.radio_button_unchecked,
          color: group == value
              ? Palette.accent(context)
              : Palette.subtle(context),
          size: 18,
        ),
      ],
    ),
  );
}
