import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:mini_sql/ui/cb_loading_overlay.dart';
import 'package:mini_sql/ui/cb_query_explain.dart';
import '../services/cb_services.dart';
import 'cb_object_tree.dart';
import 'cb_query_editor.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

  final GlobalKey<QueryEditorState> _queryEditorKey =
      GlobalKey<QueryEditorState>();

class _MainScreenState extends State<MainScreen> {
  int _selectedTabIndex = 0; // 0 = Results, 1 = Query Editor

  String? _dbPath;
  String? _selectedScope;
  String? _selectedCollection;
  Map<String, Map<String, List<String>>> _scopeCollections = {};
  //List<String> _scopes = ["_default", "Transactional"];
  List<Map<String, dynamic>> _docs = [];
  int _currentPage = 0;
  int _pageSize = 50;
  bool _hasMore = true;
  bool _isLoading = false;
  String selectedDB = "";
  String? initialQuery;

  final List<int> _pageSizeOptions = [50, 100, 500, 1000];
  String _status = "Idle";

  Future<void> _openFolder() async {
    
      CouchbaseService.closeDatabase();

    final result = await FilePicker.platform.getDirectoryPath();
    if (result == null) {
    setState(() => _isLoading = false);
    return;
  }
    setState(() {
    _isLoading = true;

    // reset parameters
    _dbPath = null;
    _selectedScope = null;
    _selectedCollection = null;
    _scopeCollections = {};
    _docs = [];
    _currentPage = 0;
    _hasMore = true;
    selectedDB = "";
    initialQuery = null;
    _selectedTabIndex = 0; 
    _status = "Idle";
  });

    try {
        
      _queryEditorKey.currentState?.closeAllTabs();
      await CouchbaseService.getPath(result);

      var scopeMap = <String, Map<String, List<String>>>{};
      scopeMap = await CouchbaseService.getOpenedDbScopes();

    //   setState(() {
    //   _dbPath = result;
    //   _scopeCollections = scopeMap;
    //   _status = "Connected to $_dbPath";
    //   _isLoading = false;
    // });

      setState(() {
        _dbPath = result;
        _scopeCollections = scopeMap;
        _selectedScope = null;
        _selectedCollection = null;
        _docs.clear();
        _status = "Connected to $_dbPath";
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
        _status = "❌ Error: $e";
      });
    }
  }

  Future<void> _loadDocs({bool reset = true}) async {
    if (_selectedScope == null || _selectedCollection == null) return;
    if (_isLoading) return;

    setState(() => _isLoading = true);
    if (reset) {
      _docs.clear();
      _currentPage = 0;
      _hasMore = true;
    }

    final rows = await CouchbaseService.queryDocs(
      dbName: "",
      scope: _selectedScope!,
      collection: _selectedCollection!,
      page: _currentPage,
      pageSize: _pageSize,
    );

    setState(() {
      _docs.addAll(rows);
      _currentPage++;
      _hasMore = rows.length == _pageSize;
      _isLoading = false;
      _status = "Loaded ${_docs.length} docs";
    });
  }

  Widget _buildDataTable() {
    if (_docs.isEmpty) {
      return const Center(child: Text("No data loaded."));
    }

    final firstDoc = _docs.first[_selectedCollection!] as Map<String, dynamic>? ?? {};
    final columns = firstDoc.keys.map((key) => DataColumn(label: Text(key))).toList();

    final rows = _docs.map((docWrapper) {
      final doc = docWrapper[_selectedCollection!] as Map<String, dynamic>? ?? {};
      return DataRow(
        cells: firstDoc.keys.map((key) {
          return DataCell(Text('${doc[key]}'));
        }).toList(),
      );
    }).toList();

    return Column(
    children: [
      // 🔹 Expand to fill available space
      Expanded(
        child: Scrollbar(
          thumbVisibility: true,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SingleChildScrollView(
              scrollDirection: Axis.vertical,
              child: DataTable(columns: columns, rows: rows),
            ),
          ),
        ),
      ),
      if (_hasMore)
        Padding(
          padding: const EdgeInsets.all(8.0),
          child: ElevatedButton(
            onPressed: _loadDocs,
            child: _isLoading
                ? const CircularProgressIndicator(color: Colors.white)
                : const Text("Load More"),
          ),
        ),
    ],
  );
  }

  @override
  Widget build(BuildContext context) {
    return LoadingOverlay (
      isLoading: _isLoading,
      child: Scaffold(
      appBar: AppBar(
        title: const Text("CBLite Management Studio"),
        actions: [
          IconButton(
            onPressed: _openFolder,
            icon: const Icon(Icons.folder_open),
            tooltip: "Open .cblite2 Folder",
          ),
        ],
      ),
      body: Row(
        children: [
          Container(
            width: 250,
            color: Colors.grey.shade200,
            child: ListView(
              children: _scopeCollections.entries.map((dbEntry) {
                final dbName = dbEntry.key;
                final scopeMap = dbEntry.value; // Map<String, List<String>>

                return ExpansionTile(
                  key: ValueKey("$_dbPath-$dbName"), // keeps expansion state
                  title: Text("🗄 $dbName"),
                  onExpansionChanged: (expanded) {
                    if (expanded) {
                      selectedDB = dbName;
                    }
                  },
                  children: [
                    ObjectTree(
                      dbName: dbName,
                      scopeMap: scopeMap,
                      onNewQuery: (scope, col) {
                        initialQuery = "SELECT * FROM `$scope`.`$col` LIMIT 10;";
                        _queryEditorKey.currentState?.addNewTab(
                          initialQuery: initialQuery,
                        );
                        setState(() => _selectedTabIndex = 1);
                      },
                      shrinkWrap: true, // 🔹 important
                    ),
                  ],
                );
              }).toList(),
            ),
          ),
          Expanded(
            child: Column(
              children: [
                // Tabs
                Container(
                  color: Colors.grey.shade300,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
                  child: Row(
                    children: [
                      Tab(
                        child: GestureDetector(
                          onTap: () => setState(() => _selectedTabIndex = 0),
                          child: Text(
                            "Explain Query",
                            style: TextStyle(
                              fontWeight: _selectedTabIndex == 0 ? FontWeight.bold : FontWeight.normal,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 20),
                      Tab(
                        child: GestureDetector(
                          onTap: () => setState(() => _selectedTabIndex = 1),
                          child: Text(
                            "Query Editor",
                            style: TextStyle(
                              fontWeight: _selectedTabIndex == 1 ? FontWeight.bold : FontWeight.normal,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  ),
                ),
                // Tab content
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(12.0),
                    child: IndexedStack(
                      index: _selectedTabIndex,
                      children: [
                        //_buildDataTable(),
                        IndexSuggestionPage(dataBaseName: selectedDB),
                        QueryEditor(
                          key: _queryEditorKey, 
                          dbName: selectedDB, 
                          initialQuery: initialQuery
                          ),
                      ],
                      )
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: Container(
        height: 24,
        color: Colors.grey.shade800,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text(
              _status,
              style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
            ),
          ),
        ),
      ),
  );
}
}
