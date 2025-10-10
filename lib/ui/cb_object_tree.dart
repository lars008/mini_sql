import 'package:flutter/material.dart';

class ObjectTree extends StatelessWidget {
  // 🔹 Structure: db → scope → [collection names]
  final String dbName;
  //final Map<String, Map<String, List<String>>> dbStructure; // scope → [collections]
  final Map<String, List<String>> scopeMap; // only scopes + collections
  final bool shrinkWrap; // 🔹 NEW flag
  // final void Function(String db, String scope)? onNewQueryFromScope;
  // final void Function(String db, String scope, String collection)? onSelectTop;
  // final void Function(String db, String scope, String collection)? onNewQueryFromCollection;
  final void Function(String scope, String collection)? onNewQuery;
  

  const ObjectTree({
    super.key,
    required this.dbName,
    required this.scopeMap,
    this.shrinkWrap = false, // 🔹 default: false (sidebar mode)
    // this.onNewQueryFromScope,
    // this.onSelectTop,
    // this.onNewQueryFromCollection,
    this.onNewQuery
  });

  @override
  Widget build(BuildContext context) {
    final listView = ListView(
      key: ValueKey("objectTree_$dbName"),
      shrinkWrap: shrinkWrap, // 🔹 important
      physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
      children: scopeMap.entries.map((scopeEntry) {
        final scopeName  = scopeEntry.key;
        final collections  = scopeEntry.value;

        // return ExpansionTile(
        //   key: PageStorageKey("db_$dbName"),
        //   leading: const Icon(Icons.storage),
        //   title: Text(dbName),
        //   children: scopeMap.entries.map((scopeEntry) {
        //     final scopeName = scopeEntry.key;
        //     final collections = scopeEntry.value;

            return ExpansionTile(
              key: ValueKey("db_${dbName}_scope_$scopeName"),
              leading: const Icon(Icons.folder),
              title: Text(scopeName),
              children: collections.map((col) {
                return ListTile(
                  key: ValueKey("db_${dbName}_scope_${scopeName}_col_$col"),
                  leading: const Icon(Icons.table_chart),
                  title: Text(col),
                  // onTap: () => onSelectTop?.call(dbName, scopeName, col),
                  trailing: PopupMenuButton<String>(
                    onSelected: (val) {
                      // if (val == "queryScope") {
                      //   onNewQueryFromScope?.call(dbName, scopeName);
                      // } else if (val == "queryCollection") {
                      //   onNewQueryFromCollection?.call(dbName, scopeName, col);
                      // }
                      if (val == "queryCollection") {
                        onNewQuery?.call(scopeName, col);
                      }           
                    },
                    itemBuilder: (ctx) => [
                      PopupMenuItem(
                        value: "queryCollection",
                        child: Text("New Query from $col"),
                      ),
                    ],
                  ),
                );
              }).toList(),
            );
      }).toList(),
    );

    return shrinkWrap
        ? listView // 🔹 inline mode (inside ExpansionTile)
        : Expanded(child: listView); // 🔹 sidebar mode
  }
}
