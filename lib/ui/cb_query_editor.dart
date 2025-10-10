import 'dart:convert';

import 'package:flutter/material.dart';
import '../services/cb_services.dart';

class QueryTab {
  String title;
  final TextEditingController controller;
  List<Map<String, dynamic>> results;
  String status;
  bool isRunning;

  QueryTab({
    required this.title,
    String? initialQuery,
  })  : controller = TextEditingController(text: initialQuery ?? "SELECT * FROM _default LIMIT 10;"),
        results = [],
        status = "Ready",
        isRunning = false;
}

class QueryEditor extends StatefulWidget {
  final String dbName; // <-- pass in which DB to query
  final String? initialQuery;
  const QueryEditor({super.key, required this.dbName, this.initialQuery});

  @override
  State<QueryEditor> createState() => QueryEditorState();
}

class QueryEditorState extends State<QueryEditor> with AutomaticKeepAliveClientMixin  {
  @override
  bool get wantKeepAlive => true;

  List<QueryTab> _tabs = [];
  int _activeTabIndex = 0;

  @override
  void initState() {
    super.initState();
    closeAllTabs();
    //addNewTab(initialQuery: widget.initialQuery); // Start with one tab
  }

  void closeAllTabs() {
    setState(() {
      _tabs.clear();
      _activeTabIndex = 0;
    });
  }

  void _addNewTab() {
    setState(() {
      _tabs.add(QueryTab(title: "Query${_tabs.length + 1}.sql"));
      _activeTabIndex = _tabs.length - 1;
    });
  }

  void addNewTab({String? initialQuery}) {
    setState(() {
      _tabs.add(QueryTab(
        title: "Query${_tabs.length + 1}.sql",
        initialQuery: initialQuery,
      ));
      _activeTabIndex = _tabs.length - 1;
    });
  }

  void _closeTab(int index) {
    setState(() {
      _tabs.removeAt(index);
      if (_activeTabIndex >= _tabs.length) {
        _activeTabIndex = _tabs.isEmpty ? 0 : _tabs.length - 1;
      }
    });
  }

  Future<void> _runQuery() async {
  if (_activeTabIndex == -1) return;
  final tab = _tabs[_activeTabIndex];

  try {
    // 👇 Use widget.dbName instead of hardcoded "test"
    final rows = await CouchbaseService.executeN1QL(
      widget.dbName,
      tab.controller.text,
    );

    setState(() {
      tab.results = rows;
    });
  } catch (e) {
    setState(() {
      tab.results = [
        {"error": e.toString()}
      ];
    });
  }
}

Widget _buildResultsTable(QueryTab tab) {
  if (tab.results.isEmpty) {
    return const Center(child: Text("No results."));
  }

  // 🔹 Step 1: Flatten all JSON documents
  List<Map<String, dynamic>> flattenedResults =
      tab.results.map((doc) => _deepFlattenMap(doc)).toList();

 // 🔹 Step 2: Collect all unique flattened keys for column headers
  final Set<String> allKeys = {};
  for (final row in flattenedResults) {
    allKeys.addAll(row.keys);
  }
  final columns = allKeys.toList();

  final int idIndex = columns.indexWhere((k) => lastSegment(k).toLowerCase() == 'id');
  if (idIndex > 0) {
    final idKey = columns.removeAt(idIndex); // full key like "branch.id" or "branch.MenuBar[0].id"
    columns.insert(0, idKey);
  }

  // if (columns.contains('id')) {
  //   columns.remove('id');
  //   columns.insert(0, 'id');
  // }

  // 🔹 Step 3: Build DataTable columns
  final dataColumns = columns.map((key) {
    final displayKey = key.contains('.') ? key.split('.').last : key;

    return DataColumn (
      label: Text (
        displayKey,
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
    );
  }).toList();


  // 🔹 Step 4: Build DataTable rows
  final dataRows = flattenedResults.map((row) {
    return DataRow(
      cells: columns.map((key) {
        final value = row[key];
        final displayValue = value?.toString() ?? '';
        return DataCell(
          SelectableText(
            displayValue,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
          ),
        );
      }).toList(),
    );
  }).toList();

  // 🔹 Step 5: Return scrollable DataTable
  // final horizontalController = ScrollController();
  // final verticalController = ScrollController();

  return LayoutBuilder(
  builder: (context, constraints) {
    final horizontalController = ScrollController();
    final verticalController = ScrollController();

    return Scrollbar(
      controller: verticalController,
      thumbVisibility: true,
      child: SingleChildScrollView(
        controller: verticalController,
        scrollDirection: Axis.vertical,
        child: Scrollbar(
          controller: horizontalController,
          thumbVisibility: true,
          child: SingleChildScrollView(
            controller: horizontalController,
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minWidth: constraints.maxWidth, // ✅ bounded now
              ),
              child: DataTable(
                border: TableBorder(
                horizontalInside: BorderSide(color: Colors.grey.shade300, width: 1),
                verticalInside: BorderSide(color: Colors.grey.shade300, width: 1), // 👈 vertical lines
                top: BorderSide(color: Colors.grey.shade400, width: 1),
                bottom: BorderSide(color: Colors.grey.shade400, width: 1),
                left: BorderSide(color: Colors.grey.shade400, width: 1),
                right: BorderSide(color: Colors.grey.shade400, width: 1),
              ),
                columns: dataColumns,
                rows: dataRows,
                headingRowColor: WidgetStateProperty.all(Colors.grey.shade200),
                columnSpacing: 20,
                dataRowMinHeight: 56,
                dataRowMaxHeight: 60,
              ),
            ),
          ),
        ),
      ),
    );
  },
);
}

/// 🔹 Helper: Deep flatten nested maps and arrays
Map<String, dynamic> _deepFlattenMap(Map<String, dynamic> map, [String prefix = '']) {
  final Map<String, dynamic> result = {};
  map.forEach((key, value) {
    final newKey = prefix.isEmpty ? key : '$prefix.$key';
    if (value is Map<String, dynamic>) {
      result.addAll(_deepFlattenMap(value, newKey));
    } else if (value is List) {
      for (int i = 0; i < value.length; i++) {
        final listValue = value[i];
        if (listValue is Map<String, dynamic>) {
          result.addAll(_deepFlattenMap(listValue, '$newKey[$i]'));
        } else {
          result['$newKey[$i]'] = listValue;
        }
      }
    } else {
      result[newKey] = value;
    }
  });
  return result;
}

String lastSegment(String key) {
  // remove array indices like [0], [1], then split by dot
  final withoutIndices = key.replaceAll(RegExp(r'\[\d+\]'), '');
  final parts = withoutIndices.split('.');
  return parts.isNotEmpty ? parts.last : key;
}

// Widget _buildResultsTable(QueryTab tab) {
//   if (tab.results.isEmpty) {
//     return const Center(child: Text("No results."));
//   }

//   // Collect all nested keys from all collections
//   final Set<String> nestedKeys = {};
//   for (final row in tab.results) {
//     for (final entry in row.entries) {
//       final value = entry.value;
//       if (value is Map<String, dynamic>) {
//         nestedKeys.addAll(value.keys);
//       }
//     }
//   }

//   // Build columns: only nestedKeys (no Collection column)
//   final columns = nestedKeys.map((k) => DataColumn(label: Text(k))).toList();

//   final rows = <DataRow>[];
//   for (final row in tab.results) {
//     for (final entry in row.entries) {
//       final value = entry.value;
//       if (value is Map<String, dynamic>) {
//         // Check if any cell in this row will have a nested table
//         bool hasNestedTable = nestedKeys.any((k) {
//           final cellValue = value[k];
//           return cellValue is List &&
//               cellValue.isNotEmpty &&
//               cellValue.first is Map;
//         });

//         // Set dynamic minHeight
//         final double minRowHeight = hasNestedTable ? 180 : 56;

//         rows.add(DataRow(
//           cells: [
//             ...nestedKeys.map((k) {
//               final cellValue = value[k];
//               if (cellValue is List &&
//                   cellValue.isNotEmpty &&
//                   cellValue.first is Map) {
//                 final listOfMaps = cellValue.cast<Map<String, dynamic>>();
//                 final colCount = listOfMaps.isNotEmpty ? listOfMaps.first.keys.length : 1;
//                 final rowCount = listOfMaps.length;
//                 final double minColWidth = 120;
//                 final double minRowHeightNested = 40;
//                 final double maxTableHeight = 300;

//                 final double tableWidth = (colCount * minColWidth).clamp(120, 800);
//                 final double tableHeight = (rowCount * minRowHeightNested).clamp(40, maxTableHeight);

//                 return DataCell(
//                   Container(
//                     constraints: BoxConstraints(
//                       minHeight: tableHeight,
//                       minWidth: tableWidth,
//                     ),
//                     child: buildListDataTable(listOfMaps),
//                   ),
//                 );
//               } else {
//                 return DataCell(
//                   Container(
//                     constraints: BoxConstraints(minHeight: minRowHeight),
//                     alignment: Alignment.centerLeft,
//                     child: SelectableText('${cellValue ?? ""}'),
//                   ),
//                 );
//               }
//             }),
//           ],
//         ));
//       } else {
//         // If value is not a map, just show empty cells
//         rows.add(DataRow(
//           cells: [
//             ...nestedKeys.map((_) => DataCell(
//               Container(
//                 constraints: const BoxConstraints(minHeight: 56),
//                 child: const SelectableText(''),
//               ),
//             )),
//           ],
//         ));
//       }
//     }
//   }

//   final horizontalController = ScrollController();
//   final verticalController = ScrollController();

//   return Scrollbar(
//     controller: verticalController,
//     thumbVisibility: true,
//     notificationPredicate: (notif) => notif.metrics.axis == Axis.vertical,
//     child: SingleChildScrollView(
//       controller: verticalController,
//       scrollDirection: Axis.vertical,
//       child: Scrollbar(
//         controller: horizontalController,
//         thumbVisibility: true,
//         notificationPredicate: (notif) => notif.metrics.axis == Axis.horizontal,
//         child: SingleChildScrollView(
//           controller: horizontalController,
//           scrollDirection: Axis.horizontal,
//           child: DataTable(columns: columns, rows: rows),
//         ),
//       ),
//     ),
//   );
// }

// You can place this method in your cb_query_editor.dart or as a helper widget.
Widget buildListDataTable(List<Map<String, dynamic>> rows) {
  if (rows.isEmpty) {
    return const Center(child: Text("No data."));
  }

  // 1. Collect all unique keys
  final allKeys = <String>{};
  for (final row in rows) {
    allKeys.addAll(row.keys);
  }

  // 2. Build columns
  final columns = allKeys.map((k) => DataColumn(label: Text(k))).toList();

  // 3. Build rows with flattening for nested maps
  List<DataRow> dataRows = rows.map((row) {
    return DataRow(
      cells: allKeys.map((k) {
        final value = row[k];
        String display;
        if (value is Map) {
          display = value.entries.map((e) => '${e.key}: ${e.value}').join(', ');
        } else {
          display = value?.toString() ?? '';
        }
        return DataCell(SelectableText(display));
      }).toList(),
    );
  }).toList();

  // 4. Add horizontal scrolling and scrollbars
  final horizontalController = ScrollController();
  final verticalController = ScrollController();

//   return SingleChildScrollView(
//   controller: verticalController,
//   scrollDirection: Axis.vertical,
//   child: SingleChildScrollView(
//     controller: horizontalController,
//     scrollDirection: Axis.horizontal,
//     child: DataTable(columns: columns, rows: dataRows),
//   ),
// );


  return Scrollbar(
    controller: horizontalController,
    thumbVisibility: true,
    notificationPredicate: (notif) => notif.metrics.axis == Axis.horizontal,
    child: SingleChildScrollView(
      controller: horizontalController,
      scrollDirection: Axis.horizontal,
      child: Scrollbar(
        controller: verticalController,
        thumbVisibility: true,
        notificationPredicate: (notif) => notif.metrics.axis == Axis.vertical,
        child: SingleChildScrollView(
          controller: verticalController,
          scrollDirection: Axis.vertical,
          child: DataTable(columns: columns, rows: dataRows),
        ),
      ),
    ),
  );
}

// Widget _buildResultsTable(QueryTab tab) {
//   if (tab.results.isEmpty) {
//     return const Center(child: Text("No results."));
//   }

//   // Collect all nested keys from all collections
//   final Set<String> nestedKeys = {};
//   for (final row in tab.results) {
//     for (final entry in row.entries) {
//       final value = entry.value;
//       if (value is Map<String, dynamic>) {
//         nestedKeys.addAll(value.keys);
//       }
//     }
//   }

//   // Build columns
//   final columns = nestedKeys.map((k) => DataColumn(label: Text(k))).toList();

//   // Build rows
//   final rows = <DataRow2>[];
//   for (final row in tab.results) {
//     for (final entry in row.entries) {
//       final value = entry.value;
//       if (value is Map<String, dynamic>) {
//         bool hasNestedTable = nestedKeys.any((k) {
//           final cellValue = value[k];
//           return cellValue is List &&
//               cellValue.isNotEmpty &&
//               cellValue.first is Map;
//         });

//         rows.add(
//           DataRow2(
//             specificRowHeight: hasNestedTable ? 180 : null,
//             cells: [
//               ...nestedKeys.map((k) {
//                 final cellValue = value[k];
//                 if (cellValue is List &&
//                     cellValue.isNotEmpty &&
//                     cellValue.first is Map) {
//                   final listOfMaps = cellValue.cast<Map<String, dynamic>>();
//                   return DataCell(
//                     ConstrainedBox(
//                       constraints: const BoxConstraints(minWidth: 200),
//                       child: buildListDataTable(listOfMaps),
//                     ),
//                   );
//                 } else {
//                   return DataCell(
//                     Padding(
//                       padding: const EdgeInsets.all(8.0),
//                       child: SelectableText('${cellValue ?? ""}'),
//                     ),
//                   );
//                 }
//               }),
//             ],
//           ),
//         );
//       } else {
//         rows.add(
//           DataRow2(
//             cells: [
//               ...nestedKeys.map((_) => const DataCell(SelectableText(''))),
//             ],
//           ),
//         );
//       }
//     }
//   }

//   final horizontalController = ScrollController();
//   final verticalController = ScrollController();

//   // ✅ Use LayoutBuilder to prevent unbounded constraints
//   return LayoutBuilder(
//     builder: (context, constraints) {
//       return Scrollbar(
//         controller: verticalController,
//         thumbVisibility: true,
//         child: SingleChildScrollView(
//           controller: verticalController,
//           scrollDirection: Axis.vertical,
//           child: SingleChildScrollView(
//             controller: horizontalController,
//             scrollDirection: Axis.horizontal,
//             child: ConstrainedBox(
//               constraints: BoxConstraints(minWidth: constraints.maxWidth),
//               child: DataTable2(
//                 columns: columns,
//                 rows: rows,
//                 columnSpacing: 16,
//                 dataRowHeight: 56,   // ✅ fallback height
//                 headingRowHeight: 56,
//               ),
//             ),
//           ),
//         ),
//       );
//     },
//   );
// }



// Widget buildListDataTable(List<Map<String, dynamic>> listOfMaps) {
//   if (listOfMaps.isEmpty) {
//     return const Text("No data");
//   }

//   // Collect all keys from all maps so all rows have consistent columns
//   final Set<String> allKeys = {};
//   for (final map in listOfMaps) {
//     allKeys.addAll(map.keys);
//   }

//   final columns = allKeys.map((k) => DataColumn(label: Text(k))).toList();

//   final rows = <DataRow2>[];
//   for (final map in listOfMaps) {
//     // detect if this row contains a nested list of maps
//     bool hasNestedTable = allKeys.any((k) {
//       final v = map[k];
//       return v is List && v.isNotEmpty && v.first is Map<String, dynamic>;
//     });

//     rows.add(DataRow2(
//       specificRowHeight: hasNestedTable ? 180 : null, // taller row if nested table
//       cells: [
//         ...allKeys.map((k) {
//           final value = map[k];
//           if (value is List && value.isNotEmpty && value.first is Map) {
//             final nestedList = value.cast<Map<String, dynamic>>();
//             return DataCell(
//               ConstrainedBox(
//                 constraints: const BoxConstraints(minWidth: 200, maxHeight: 300),
//                 child: SingleChildScrollView(
//                   scrollDirection: Axis.horizontal,
//                   child: buildListDataTable(nestedList), // recursive
//                 ),
//               ),
//             );
//           } else {
//             return DataCell(
//               Padding(
//                 padding: const EdgeInsets.all(6.0),
//                 child: SelectableText('${value ?? ""}'),
//               ),
//             );
//           }
//         }),
//       ],
//     ));
//   }

//   return SingleChildScrollView(
//     scrollDirection: Axis.horizontal,
//     child: DataTable2(
//       columns: columns,
//       rows: rows,
//       columnSpacing: 12,
//       horizontalMargin: 8,
//       headingRowHeight: 42,
//       dataRowHeight: 56, // default row height
//       dividerThickness: 1.2,
//     ),
//   );
// }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    
    if (_tabs.isEmpty) {
      // return Center(
      //   child: ElevatedButton.icon(
      //     onPressed: _addNewTab,
      //     icon: const Icon(Icons.add),
      //     label: const Text("New Query"),
      //   ),
      // );
      return Center(
        child: Text("No open Collection."),
      );
    }

    final activeTab = _tabs[_activeTabIndex];

    return Column(
      children: [
        // 🔹 Tabs Row
        Container(
          color: Colors.grey.shade300,
          child: Row(
            children: [
              for (int i = 0; i < _tabs.length; i++)
                Container(
                  margin: const EdgeInsets.only(right: 4),
                  decoration: BoxDecoration(
                    color: i == _activeTabIndex
                        ? Colors.white
                        : Colors.grey.shade200,
                    border: Border(
                      bottom: BorderSide(
                        color: i == _activeTabIndex
                            ? Colors.blue
                            : Colors.transparent,
                        width: 2,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () => setState(() => _activeTabIndex = i),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          child: Text(
                            _tabs[i].title,
                            style: TextStyle(
                              fontWeight: i == _activeTabIndex
                                  ? FontWeight.bold
                                  : FontWeight.normal,
                            ),
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => _closeTab(i),
                        child: const Padding(
                          padding: EdgeInsets.only(right: 6),
                          child: Icon(Icons.close, size: 16),
                        ),
                      ),
                    ],
                  ),
                ),
              IconButton(
                onPressed: _addNewTab,
                icon: const Icon(Icons.add),
                tooltip: "New Query",
              )
            ],
          ),
        ),

        // 🔹 Query Editor + Run Button
        Padding(
          padding: const EdgeInsets.all(8.0),
          child: TextField(
            controller: activeTab.controller,
            maxLines: 5,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              labelText: "N1QL Query",
            ),
          ),
        ),
        Row(
          children: [
            ElevatedButton.icon(
              onPressed: activeTab.isRunning
                  ? null
                  : () => _runQuery(),
              icon: const Icon(Icons.play_arrow),
              label: const Text("Run"),
            ),
            const SizedBox(width: 16),
            Text(activeTab.status),
          ],
        ),
        const Divider(),

        // 🔹 Query Results
        //Expanded(child: _buildResultsTable(activeTab)),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(8.0),
            child: _buildResultsTable(activeTab),
          ),
        ),
      ],
    );
  }
}
