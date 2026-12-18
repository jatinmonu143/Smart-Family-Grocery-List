part of '../../app/app.dart';

extension Files on ViewState {
  Future<void> shareText(String message) async {
    await SharePlus.instance.share(ShareParams(text: message));
  }

  Future<void> shareList(Data l) async {
    final option = await choose('Share a static copy', {
      'basic': 'Items and quantities',
      'checked': 'Include purchased status',
      'full': 'Include status and estimated total',
    });
    if (option == null) return;
    final items = r.contents(l.id);
    await shareText(
      [
        l.name,
        for (final i in items)
          '${option == "basic"
              ? "•"
              : i.bought
              ? "☑"
              : "☐"} ${i.name} — ${i.amount}',
        if (option == 'full')
          'Estimated total · ${r.cash(items.sum((i) => i.estimate), l.s("currency"))} ${l["currency"]}',
        'Static copy · No live updates',
      ].join('\n'),
    );
  }

  Future<Uint8List?> pickBytes() async {
    final result = await FilePicker.pickFiles();
    if (result.isEmpty) return null;
    final file = result.first;
    require(
      (await file.length() ?? 0) < 30000000,
      'Choose a file under 30 MB.',
    );
    return file.readAsBytes();
  }

  Future<void> csvSave(String name, List<List<dynamic>> data) async {
    final safe = data
        .map(
          (row) => row
              .map(
                (v) => v is String && RegExp(r'^\s*[=+@-]').hasMatch(v)
                    ? "'$v"
                    : v,
              )
              .toList(),
        )
        .toList();
    final bytes = utf8.encode(const ListToCsvConverter().convert(safe));
    if (await FilePicker.saveFile(
          fileName: '$name.csv',
          bytes: bytes,
          mimeType: 'text/csv',
        ) !=
        null) {
      toast('CSV saved');
    }
  }

  Future<void> exportList(Data list) => csvSave('groceries', [
    ['name', 'quantity', 'unit', 'price', 'category', 'currency'],
    for (final i in r.contents(list.id))
      [
        i.name,
        decimal(i.i('qty'), 3),
        i['unit'],
        decimal(i.i('price')),
        r.cats.byId(i['category']).name,
        list['currency'],
      ],
  ]);
  Future<void> importList() async {
    final bytes = await pickBytes();
    if (bytes == null) return;
    final csv = const CsvToListConverter(
      shouldParseNumbers: false,
      eol: '\n',
      allowInvalid: false,
    ).convert(utf8.decode(bytes).replaceAll('\r\n', '\n'));
    require(
      csv.length > 1 &&
          csv.first.join(',').toLowerCase() ==
              'name,quantity,unit,price,category,currency',
      'Use the six-column header shown on this screen.',
    );
    final data = <Data>[];
    String? code;
    for (final (index, line) in csv.skip(1).indexed) {
      final msg =
          'Check row ${index + 2}. Use a known category, valid unit, positive quantity and one supported currency.';
      require(line.length == 6, msg);
      final cells = line.map((v) => v.toString().trim()).toList();
      final cat = r.cats
          .where((c) => c.name.toLowerCase() == cells[4].toLowerCase())
          .firstOrNull;
      code ??= cells[5];
      require(
        cells[0].isNotEmpty &&
            cells[0].length <= 250 &&
            cat != null &&
            (parseFixed(cells[1], 3) ?? 0) > 0 &&
            units.contains(cells[2]) &&
            parseFixed(cells[3]) != null &&
            currencies.contains(code) &&
            code == cells[5],
        msg,
      );
      data.add({
        'name': cells[0],
        'qty': parseFixed(cells[1], 3),
        'unit': cells[2],
        'price': parseFixed(cells[3]),
        'category': cat!.id,
      });
    }
    if (!await confirm(
      'Import ${data.length} groceries?',
      data
          .take(6)
          .map((e) => '${e.name} · ${e.amount} · ${r.cash(e.estimate, code)}')
          .join('\n'),
      'Import',
    )) {
      return;
    }
    final lid = await r.write((w) async {
      final lid = await w.put('lists', {
        'name': 'Imported · ${day(DateTime.now())}',
        'currency': code,
      });
      for (final row in data) {
        await w.item({...row, 'lid': lid});
      }
      return lid;
    });
    push('list?id=$lid');
  }

  Widget files() => frame('Import & Export', [
    if (r.editor) ...[
      section('Import data'),
      tile(
        Icons.upload_file,
        'Import Grocery List CSV',
        () => guard(importList),
      ),
      sub('Use UTF-8 and the header below. Export a list for an example.'),
      gap,
      const SelectableText('name,quantity,unit,price,category,currency'),
    ],
    space,
    tile(Icons.settings_backup_restore, 'Restore backup', () => push('backup')),
    section('Export data'),
    for (final option in ['List CSV', 'List text'])
      tile(
        Icons.checklist,
        option,
        () => guard(() async {
          require(r.lists.isNotEmpty, 'Create a list before exporting.');
          final choice = await choose(option, labels(r.lists));
          if (choice == null) return;
          final list = r.lists.byId(choice);
          if (option == 'List CSV') {
            await exportList(list);
          } else {
            await shareList(list);
          }
        }),
      ),
    monthNav(),
    for (final monthly in [true, false])
      tile(
        Icons.download_outlined,
        monthly ? 'Monthly expense CSV' : 'Shopping history CSV',
        () => guard(
          () => csvSave(monthly ? 'expenses-${month(period)}' : 'history', [
            [
              'date',
              'store',
              'list',
              'payer',
              'payment',
              'currency',
              'subtotal',
              'discount',
              'charges',
              'total',
              'notes',
              'items',
            ],
            for (final e in r.expenses.where(
              (e) => !monthly || e.s('date').startsWith(month(period)),
            ))
              [
                e['date'],
                e.name,
                e.s('listName'),
                e['payer'],
                e['method'],
                e['currency'],
                decimal(e.i('subtotal')),
                decimal(e.i('discount')),
                decimal(e.i('extra')),
                decimal(e.i('total')),
                e.s('notes'),
                r
                    .receipt(e.id)
                    .map(
                      (l) => '${l.name} ${l.amount} @ ${decimal(l.i("price"))}',
                    )
                    .join(' | '),
              ],
          ]),
        ),
      ),
  ]);
  Future<File> safetyFile() async => File(
    '${(await getApplicationSupportDirectory()).path}/before-restore.grocery',
  );
  Future<void> backupAction(String mode) async {
    final archive = Archive(r);
    final password = text('password');
    if (mode == 'Restore' || mode == 'Safety') {
      final file = await safetyFile();
      if (mode == 'Safety') {
        require(await file.exists(), 'No safety backup on this device.');
      }
      final bytes = mode == 'Safety'
          ? await file.readAsBytes()
          : await pickBytes();
      if (bytes == null) return;
      final doc = await decodeArchive((bytes, password));
      await archive.restore(doc);
      if (!await confirm(
        'Replace all local data?',
        'Backup from ${doc["date"]}\n${doc["homes"].length} households, ${doc["lists"].length} lists, ${doc["expenses"].length} expenses. Connections will be detached. This replaces any previous safety copy.',
        'Restore',
      )) {
        return;
      }
      require(!sync.busy, 'Wait for synchronization to finish.');
      await file.writeAsBytes(await archive.create(), flush: true);
      await sync.logout();
      await archive.restore(doc, preview: false);
      await alerts.refresh();
      go('home');
      toast('Local backup restored');
      return;
    }
    require(
      password.isEmpty || password.length >= 8,
      'Use at least eight characters.',
    );
    final bytes = await archive.create(password);
    final name = 'family-${day(DateTime.now())}.grocery';
    if (mode == 'Share') {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, mimeType: 'application/octet-stream')],
          fileNameOverrides: [name],
        ),
      );
    } else {
      if (await FilePicker.saveFile(bytes: bytes, fileName: name) == null) {
        return;
      }
      await r.settings({
        'backup':
            '${DateFormat.yMMMd().add_jm().format(DateTime.now())} · ${bytes.length} bytes',
      });
      toast('Backup saved');
    }
  }

  Widget backup() => frame('Backup & Restore', [
    panel([
      title('Local SQLite backup'),
      gap,
      sub(r.pref('backup', 'No backup saved yet')),
    ], color: c.primaryContainer),
    sub(
      'Includes all local households. Restores become offline copies. Keep your file private. Leave the password blank for an unencrypted file.',
    ),
    space,
    field('password', 'Backup password (optional)', password: true),
    btn('Create Backup', () => backupAction('Save'), icon: Icons.save_alt),
    gap,
    OutlinedButton(
      onPressed: () => submit(() => backupAction('Share')),
      child: const Text('Share Backup'),
    ),
    space,
    btn('Restore Backup', () => backupAction('Restore'), icon: Icons.restore),
    gap,
    link(
      'Restore previous safety copy',
      () => submit(() => backupAction('Safety')),
    ),
    sub(
      'A private, unencrypted safety copy is made on this device before restore.',
    ),
  ]);
}
