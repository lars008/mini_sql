import 'dart:convert';
import 'package:cbl/cbl.dart';
import 'package:flutter/material.dart';
import 'package:cbl_flutter/cbl_flutter.dart';
import 'package:mini_sql/services/cb_services.dart';


class QueryTabExplain {
  String title;
  final TextEditingController controller;
  List<Map<String, dynamic>> results;
  String status;
  bool isRunning;

  QueryTabExplain({
    required this.title,
    String? initialQuery,
  })  : controller = TextEditingController(text: initialQuery ?? "SELECT * FROM _default LIMIT 10;"),
        results = [],
        status = "Ready",
        isRunning = false;
}

class IndexSuggestionPage extends StatefulWidget {
  final String dataBaseName;

  const IndexSuggestionPage({super.key, required this.dataBaseName});

  @override
  State<IndexSuggestionPage> createState() => _IndexSuggestionPageState();
}

class _IndexSuggestionPageState extends State<IndexSuggestionPage> with AutomaticKeepAliveClientMixin {
  
  @override
  // TODO: implement wantKeepAlive
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
  }

  final TextEditingController _queryController = TextEditingController();
  List<String> suggestions = [];
  String rawExplain = "";
  String errorMessage = "";

  Future<void> runQueryAndSuggest() async {
    try {
      setState(() {
        rawExplain = "";
        errorMessage = "";
        suggestions = [];
      });

      final n1ql = _queryController.text.trim();
      final dataBase = widget.dataBaseName;

      if (n1ql.isEmpty) {
        setState(() => errorMessage = "⚠️ Please enter a N1QL query.");
        return;
      }

      final couchbaseService = CouchbaseService(); // or get from dependency injection
      final showSuggestions = await couchbaseService.runQueryAndSuggest(
        dataBase, 
        n1ql
      );
      final explanation = await couchbaseService.explainQuery(
        dataBase, 
        n1ql
      );

      setState(() {
        rawExplain = explanation;
        suggestions = showSuggestions;
      });
    } catch (e) {
      setState(() => errorMessage = "❌ Error: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    if (widget.dataBaseName.isEmpty) {
      return const Center(child: Text("No open Collection."));
    }

    return Scaffold(
      appBar: AppBar(title: const Text("N1QL Index Suggestions")),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            TextField(
              controller: _queryController,
              decoration: InputDecoration(
                labelText: "Enter N1QL query",
                hintText: "SELECT * FROM `scope`.`collection` WHERE [field] = ['value']",
                border: const OutlineInputBorder(),
              ),
              maxLines: 3,
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: runQueryAndSuggest,
              child: const Text("Run Query & Analyze"),
            ),
            const SizedBox(height: 12),
            if (errorMessage.isNotEmpty)
              Text(errorMessage, style: const TextStyle(color: Colors.red)),
            if (rawExplain.isNotEmpty) ...[
              const Text("Explain Plan:",
                  style: TextStyle(fontWeight: FontWeight.bold)),
              Container(
                padding: const EdgeInsets.all(8),
                margin: const EdgeInsets.symmetric(vertical: 8),
                color: Colors.grey.shade200,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Text(rawExplain, style: const TextStyle(fontSize: 12)),
                ),
              ),
            ],
            Expanded(
              child: ListView.builder(
                itemCount: suggestions.length,
                itemBuilder: (context, index) {
                  return Card(
                    child: ListTile(
                      leading: const Icon(Icons.lightbulb, color: Colors.orange),
                      title: Text(suggestions[index]),
                    ),
                  );
                },
              ),
            )
          ],
        ),
      ),
    );
  }
}
