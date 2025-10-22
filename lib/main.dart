import 'dart:async';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Hive.initFlutter();
  await Hive.openBox('folders');
  await Hive.openBox('cards');
  await _prepopulateIfNeeded();
  runApp(CardOrganizerApp());
}

Future<void> _prepopulateIfNeeded() async {
  final foldersBox = Hive.box('folders');
  final cardsBox = Hive.box('cards');

  if (foldersBox.isEmpty) {
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final suits = ['Hearts', 'Spades', 'Diamonds', 'Clubs'];

    for (final s in suits) {
      await foldersBox.add({'name': s, 'created_at': timestamp});
    }

    for (final suit in suits) {
      for (int rank = 1; rank <= 13; rank++) {
        final name = _rankToName(rank) + ' of ' + suit;
        await cardsBox.add({
          'name': name,
          'rank': rank,
          'suit': suit,
          'image': null,
          'folder_key': null,
          'created_at': timestamp,
        });
      }
    }
  }
}

String _rankToName(int rank) {
  if (rank == 1) return 'Ace';
  if (rank == 11) return 'Jack';
  if (rank == 12) return 'Queen';
  if (rank == 13) return 'King';
  return rank.toString();
}

String _suitEmoji(String suit) {
  switch (suit.toLowerCase()) {
    case 'hearts':
      return '♥';
    case 'spades':
      return '♠';
    case 'diamonds':
      return '♦';
    case 'clubs':
      return '♣';
    default:
      return '🂠';
  }
}

class HiveRepo {
  static final _folders = Hive.box('folders');
  static final _cards = Hive.box('cards');

  // ------------------ FOLDERS ------------------
  static List<MapEntry<dynamic, Map>> getAllFolders() {
    return _folders
        .toMap()
        .entries
        .map((e) => MapEntry(e.key, Map<String, dynamic>.from(e.value)))
        .toList(growable: false);
  }

  static Future<int> createFolder(String name) async {
    final exists = _folders.values.any(
      (v) => (v['name'] as String).toLowerCase() == name.toLowerCase(),
    );
    if (exists) throw Exception('Folder with same name exists');
    return await _folders.add({
      'name': name,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  static Future<void> updateFolder(dynamic key, String newName) async {
    final old = _folders.get(key);
    final created = (old != null && old['created_at'] != null)
        ? old['created_at']
        : DateTime.now().millisecondsSinceEpoch;
    await _folders.put(key, {'name': newName, 'created_at': created});
  }

  static Future<void> deleteFolder(dynamic key) async {
    for (final entry in _cards.toMap().entries) {
      final c = Map<String, dynamic>.from(entry.value);
      if (c['folder_key'] == key) {
        c['folder_key'] = null;
        await _cards.put(entry.key, c);
      }
    }
    await _folders.delete(key);
  }

  static Future<int> folderCount(dynamic folderKey) async {
    int count = 0;
    for (final e in _cards.toMap().entries) {
      final c = Map<String, dynamic>.from(e.value);
      if (c['folder_key'] == folderKey) count++;
    }
    return count;
  }

  // ------------------ CARDS ------------------
  static List<MapEntry<dynamic, Map>> getCardsByFolderKey(dynamic folderKey) {
    final list = <MapEntry<dynamic, Map>>[];
    for (final e in _cards.toMap().entries) {
      final c = Map<String, dynamic>.from(e.value);
      if (c['folder_key'] == folderKey) list.add(MapEntry(e.key, c));
    }
    list.sort(
      (a, b) => (a.value['rank'] as int).compareTo(b.value['rank'] as int),
    );
    return list;
  }

  static List<MapEntry<dynamic, Map>> getUnassignedCards() {
    final list = <MapEntry<dynamic, Map>>[];
    for (final e in _cards.toMap().entries) {
      final c = Map<String, dynamic>.from(e.value);
      if (c['folder_key'] == null) list.add(MapEntry(e.key, c));
    }
    list.sort(
      (a, b) =>
          (a.value['suit'] as String).compareTo(b.value['suit'] as String) != 0
          ? (a.value['suit'] as String).compareTo(b.value['suit'] as String)
          : (a.value['rank'] as int).compareTo(b.value['rank'] as int),
    );
    return list;
  }

  static Future<void> addCardToFolder(
    dynamic cardKey,
    dynamic folderKey,
  ) async {
    final c = Map<String, dynamic>.from(_cards.get(cardKey));
    c['folder_key'] = folderKey;
    await _cards.put(cardKey, c);
  }

  static Future<void> updateCard(
    dynamic cardKey,
    Map<String, dynamic> newData,
  ) async {
    await _cards.put(cardKey, newData);
  }

  static Future<void> deleteCard(dynamic cardKey) async {
    await _cards.delete(cardKey);
  }
}

// ------------------ APP ------------------
class CardOrganizerApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Card Organizer (Hive)',
      theme: ThemeData(primarySwatch: Colors.teal),
      home: FoldersScreen(),
    );
  }
}

// ------------------ FOLDERS SCREEN ------------------
class FoldersScreen extends StatefulWidget {
  @override
  _FoldersScreenState createState() => _FoldersScreenState();
}

class _FoldersScreenState extends State<FoldersScreen> {
  Future<void> _refresh() async => setState(() {});

  Future<void> _createFolderDialog() async {
    final controller = TextEditingController();
    final res = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Create Folder'),
        content: TextField(
          controller: controller,
          decoration: InputDecoration(labelText: 'Folder Name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: Text('Create'),
          ),
        ],
      ),
    );

    if (res != null && res.isNotEmpty) {
      try {
        await HiveRepo.createFolder(res);
        _refresh();
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Folder created')));
      } catch (e) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final folders = HiveRepo.getAllFolders();
    return Scaffold(
      appBar: AppBar(
        title: Text('Folders'),
        actions: [
          IconButton(
            onPressed: _createFolderDialog,
            icon: Icon(Icons.create_new_folder),
          ),
          IconButton(onPressed: _refresh, icon: Icon(Icons.refresh)),
        ],
      ),
      body: folders.isEmpty
          ? Center(child: Text('No folders'))
          : Padding(
              padding: EdgeInsets.all(8),
              child: GridView.count(
                crossAxisCount: MediaQuery.of(context).size.width > 600 ? 4 : 2,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                children: folders.map((entry) {
                  final key = entry.key;
                  final folder = entry.value;
                  return FutureBuilder<int>(
                    future: HiveRepo.folderCount(key),
                    builder: (context, snap) {
                      final count = snap.data ?? 0;
                      final preview = HiveRepo.getCardsByFolderKey(key);
                      final previewCard = preview.isNotEmpty
                          ? preview.first.value
                          : null;

                      return GestureDetector(
                        onTap: () async {
                          await Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => CardsScreen(
                                folderKey: key,
                                folderMap: folder,
                              ),
                            ),
                          );
                          _refresh();
                        },
                        child: Card(
                          elevation: 3,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            children: [
                              Expanded(
                                child: Container(
                                  color: Colors.teal.shade50,
                                  child: Center(
                                    child: previewCard != null
                                        ? Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                _suitEmoji(previewCard['suit']),
                                                style: TextStyle(fontSize: 44),
                                              ),
                                              SizedBox(height: 6),
                                              Text(
                                                previewCard['name'],
                                                textAlign: TextAlign.center,
                                              ),
                                            ],
                                          )
                                        : Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                _suitEmoji(folder['name']),
                                                style: TextStyle(fontSize: 44),
                                              ),
                                              SizedBox(height: 6),
                                              Text('No cards'),
                                            ],
                                          ),
                                  ),
                                ),
                              ),
                              ListTile(
                                dense: true,
                                title: Text(folder['name']),
                                trailing: CircleAvatar(
                                  radius: 16,
                                  backgroundColor: count >= 6
                                      ? Colors.red
                                      : Colors.teal,
                                  child: Text(
                                    '$count',
                                    style: TextStyle(color: Colors.white),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                }).toList(),
              ),
            ),
      floatingActionButton: FloatingActionButton(
        child: Icon(Icons.add),
        onPressed: _createFolderDialog,
      ),
    );
  }
}

// ------------------ CARDS SCREEN ------------------
class CardsScreen extends StatefulWidget {
  final dynamic folderKey;
  final Map folderMap;

  CardsScreen({required this.folderKey, required this.folderMap});

  @override
  _CardsScreenState createState() => _CardsScreenState();
}

class _CardsScreenState extends State<CardsScreen> {
  List<MapEntry<dynamic, Map>> cards = [];
  int folderCount = 0;
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => loading = true);
    cards = HiveRepo.getCardsByFolderKey(widget.folderKey);
    folderCount = await HiveRepo.folderCount(widget.folderKey);
    setState(() => loading = false);
  }

  Future<void> _showAddCardSheet() async {
    final unassigned = HiveRepo.getUnassignedCards();
    if (unassigned.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('No unassigned cards')));
      return;
    }

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return Container(
          height: MediaQuery.of(ctx).size.height * 0.7,
          padding: EdgeInsets.all(12),
          child: Column(
            children: [
              Text(
                'Select card to add to ${widget.folderMap['name']}',
                style: TextStyle(fontSize: 18),
              ),
              SizedBox(height: 8),
              Expanded(
                child: GridView.builder(
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    childAspectRatio: 0.7,
                  ),
                  itemCount: unassigned.length,
                  itemBuilder: (context, i) {
                    final e = unassigned[i];
                    final c = e.value;
                    return GestureDetector(
                      onTap: () async {
                        Navigator.pop(ctx);
                        await _tryAddCardToFolder(e.key, c);
                      },
                      child: Card(
                        child: Column(
                          children: [
                            Expanded(
                              child: Center(
                                child: Text(
                                  _suitEmoji(c['suit'] as String),
                                  style: TextStyle(fontSize: 36),
                                ),
                              ),
                            ),
                            Padding(
                              padding: EdgeInsets.all(4),
                              child: Text(
                                c['name'],
                                textAlign: TextAlign.center,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
    _load();
  }

  Future<void> _tryAddCardToFolder(dynamic cardKey, Map c) async {
    if (folderCount >= 6) {
      await showDialog(
        context: context,
        builder: (_) => AlertDialog(
          title: Text('Folder Full'),
          content: Text('This folder can hold max 6 cards.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('OK'),
            ),
          ],
        ),
      );
      return;
    }
    await HiveRepo.addCardToFolder(cardKey, widget.folderKey);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${c['name']} added to ${widget.folderMap['name']}'),
      ),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final warning = folderCount < 3
        ? Container(
            color: Colors.yellow.shade100,
            padding: EdgeInsets.all(8),
            child: Row(
              children: [
                Icon(Icons.warning, color: Colors.orange),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Warning: You need at least 3 cards in this folder.',
                  ),
                ),
              ],
            ),
          )
        : SizedBox.shrink();

    return Scaffold(
      appBar: AppBar(title: Text(widget.folderMap['name'])),
      floatingActionButton: FloatingActionButton(
        onPressed: folderCount >= 6 ? null : _showAddCardSheet,
        backgroundColor: folderCount >= 6 ? Colors.grey : null,
        child: Icon(Icons.add),
      ),
      body: Column(
        children: [
          warning,
          Expanded(
            child: loading
                ? Center(child: CircularProgressIndicator())
                : (cards.isEmpty
                      ? Center(child: Text('No cards in this folder'))
                      : GridView.builder(
                          padding: EdgeInsets.all(8),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount:
                                    MediaQuery.of(context).size.width > 600
                                    ? 6
                                    : 3,
                                childAspectRatio: 0.7,
                                crossAxisSpacing: 8,
                                mainAxisSpacing: 8,
                              ),
                          itemCount: cards.length,
                          itemBuilder: (context, i) {
                            final e = cards[i];
                            final c = e.value;
                            return Card(
                              child: Column(
                                children: [
                                  Expanded(
                                    child: Center(
                                      child: Text(
                                        _suitEmoji(c['suit']),
                                        style: TextStyle(fontSize: 36),
                                      ),
                                    ),
                                  ),
                                  Padding(
                                    padding: EdgeInsets.all(4),
                                    child: Text(
                                      c['name'],
                                      textAlign: TextAlign.center,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        )),
          ),
        ],
      ),
    );
  }
}
