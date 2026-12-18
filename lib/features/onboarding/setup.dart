part of '../../app/app.dart';

extension Setup on ViewState {
  Widget welcome() {
    final i = int.parse(val('slide', '0'));
    final info = [
      (
        'basket',
        'Make shopping simpler.',
        'Organize groceries by aisle, track quantities and check them off in store, even offline.',
      ),
      (
        'family',
        'One list for the whole family.',
        'Assign items at home and enable live sharing when everyone is ready.',
      ),
      (
        'receipt',
        'Know where your money goes.',
        'Set a monthly goal and see how each grocery trip changes your budget.',
      ),
    ][i];
    return frame(
      '',
      [
        Row(
          children: [
            art('icon', 40),
            gap,
            Expanded(child: title('Smart Family Grocery', 16)),
            link('Skip', () => go('setup')),
          ],
        ),
        space,
        space,
        Center(child: art(info.$1, 310)),
        space,
        title(info.$2, 30),
        gap,
        sub(info.$3),
        space,
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (int j = 0; j < 3; j++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: i == j ? 26 : 8,
                height: 8,
                margin: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: i == j ? c.primary : c.outlineVariant,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
          ],
        ),
      ],
      footer: btn(i == 2 ? 'Get Started' : 'Continue', () async {
        if (i == 2) {
          go('setup');
        } else {
          set('slide', '${i + 1}');
        }
      }, icon: Icons.arrow_forward),
    );
  }

  Widget setup() => frame(
    r.homes.isEmpty ? '' : 'New Household',
    [
      Center(child: art('kitchen', 188)),
      space,
      title('Let’s set up your household.', 26),
      gap,
      sub('No account required. Start organizing your groceries right away.'),
      space,
      field(
        'user',
        'Your display name',
        required: true,
        initial: r.pref('user'),
      ),
      field('name', 'Household name', required: true),
      pick('code', 'Currency', choices(currencies), initial: r.currency),
      field('amount', 'Monthly budget (optional)', digits: 2, positive: true),
      panel([
        const Text('Your grocery data stays available offline.'),
      ], color: c.primaryContainer),
    ],
    footer: btn('Get Started', () async {
      await r.createHome(
        text('user'),
        text('name'),
        val('code'),
        numAt('amount'),
      );
      go('home');
    }, icon: Icons.shopping_basket_outlined),
  );
}
