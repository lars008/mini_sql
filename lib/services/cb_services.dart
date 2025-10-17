import 'dart:convert';
import 'dart:io';
import 'package:cbl/cbl.dart';
import 'package:path/path.dart' as p;
import 'package:cbl_flutter/cbl_flutter.dart';

class CouchbaseService {
  static final Map<String, Database> _db = {};

  static Future<void> getPath(String path) async {
    String replacedPath = path.replaceAll('\\', '/');
    //final config = Directory(replacedPath);

    final databases = await listDatabases(replacedPath);
    final config = DatabaseConfiguration(directory: replacedPath);
    for (final dbName in databases) {
      final db = await openDatabase(dbName, config);
    }
  }

  static Future<Database> openDatabase(String name, final config) async {
    if (_db.containsKey(name)) {
      return _db[name]!;
    }

    final db = await Database.openAsync(name, config);
    _db[name] = db;
    return db;
  }

  static Future<void> closeDatabase() async {
    if (_db.isEmpty) return;
    for (final db in _db.values) {
    await db.close();
  }
  _db.clear();
  }

  static Future<List<String>> listDatabases(final databaseDir) async {
    final dir = Directory(databaseDir);
    final entities = await dir.list().toList();

    final dbs = entities
      .whereType<Directory>()
      .where((d) => d.path.endsWith('.cblite2'))
      .map((d) => p.basenameWithoutExtension(d.path)) // << safer
      .toList();

    return dbs;
    // final dbs = await databaseDir
    //     .list()
    //     .where((entity) => entity is Directory && entity.path.endsWith('.cblite2'))
    //     .map((entity) => entity.uri.pathSegments.last.replaceAll('.cblite2', ''))
    //     .toList();

    // return dbs;
  }

  // static Future<List<String>> getScopes() async {
  //   final scopes = await _db?.scopes;
  //   return scopes?.map((s) => s.name).toList() ?? [];
  // }

  // static Future<List<String>> getCollections(String scope) async {
  //   final sc = await _db?.scope(scope);   // may return null
  //   final collections = await sc?.collections;
  //   return collections?.map((c) => c.name).toList() ?? [];
  // }

  /// Get scopes + collections of each opened database
  static Future<Map<String, Map<String, List<String>>>> getOpenedDbScopes() async {
    final result = <String, Map<String, List<String>>>{};

    for (final entry in _db.entries) {
      final dbName = entry.key;
      final  db = entry.value;

      final List<Scope> scopes = await db.scopes; // Map<String, List<Collection>>
      final scopeMap = <String, List<String>>{};

      for (final scope in scopes) {
      final collections = await scope.collections;
      scopeMap[scope.name] = collections.map((c) => c.name).toList();
    }

      result[dbName] = scopeMap;
    }

    return result;
  }

  static Future<List<Map<String, dynamic>>> queryDocs({
    required String dbName,
    required String scope,
    required String collection,
    required int page,
    required int pageSize,
  }) async {
     final db = _db[dbName]; // ✅ pick a database
    if (db == null) return [];

    final sc = await db.scope(scope);        // ✅ scope belongs to a Database
    final col = await sc?.collection(collection);
    if (col == null) return [];

    final query = await db.createQuery(
      'SELECT * FROM `$collection` LIMIT $pageSize OFFSET ${page * pageSize}',
    );

    final resultSet = await query.execute();
    final results = <Map<String, dynamic>>[];

    await for (final row in resultSet.asStream()) {
      results.add(row.toPlainMap());
    }

    return results;
  }

  // 🔹 Execute raw N1QL
  static Future<List<Map<String, dynamic>>> executeN1QL(
      String dbName,
      String queryStr
    ) async {
    try {
      
      final db = _db[dbName];
      if (db == null) return [];

      final queryLowerCase = queryStr.toLowerCase();

      if (queryLowerCase.contains('update') || queryLowerCase.contains('insert')) {
        final id = getID(queryStr);
        final setValues = parseN1qlUpdateToMap(queryStr);
        final scopeCollection = getScopeCollection(queryStr);
        if (scopeCollection.length != 2) {
          throw Exception("Could not parse scope/collection from query.");
        } else {
            if (id == 'UNKNOWN_ID' || setValues.isEmpty) {
              throw Exception("Could not parse ID or SET values from the query.");
            } else {
              await CouchbaseService().upsertDocument(
                db,
                id,
                scopeCollection[1], // collection
                scopeCollection[0], // scope
                setValues
              );
              return [{'result': 'Document $id upserted successfully'}]; //collection.refresh
            }
        }
      } else {

        final query = await db.createQuery(queryStr);
        final resultSet = await query.execute();

        final result = await resultSet.allResults(); // ✅ Collect everything
        return result.map((row) => row.toPlainMap()).toList();
      }

      
    }
    catch (e)
    {
      throw Exception('Error executing N1QL: $e.${e.toString()}');
    }
  }

  static String getID(String n1qlQuery) {
    final idRegex = RegExp(r'WHERE\s+META\(\)\.id\s*=\s*"([^"]+)"', caseSensitive: false);
    final idMatch = idRegex.firstMatch(n1qlQuery);
    final docId = idMatch?.group(1) ?? 'UNKNOWN_ID';
    return docId;
  }

  static List<String> getScopeCollection(String n1qlQuery) {
    final collectionRegex =
        RegExp(r'UPDATE\s+`[^`]+`\.`([^`]+)`\.`([^`]+)`', caseSensitive: false);
    final collectionMatch = collectionRegex.firstMatch(n1qlQuery);
    final scopeName = collectionMatch?.group(1);
    final collectionName = collectionMatch?.group(2);


    if (scopeName == null || collectionName == null) {
      //print('❌ Could not parse scope/collection from query.');
      return [];
    } else {
      return [scopeName, collectionName];
    }
  }

 static Map<String, dynamic> parseN1qlUpdateToMap(String n1qlQuery) {
  // Extract JSON fields inside the SET clause
  final setSectionRegex = RegExp(r'SET([\s\S]*?)WHERE', caseSensitive: false);
  final setSectionMatch = setSectionRegex.firstMatch(n1qlQuery);
  final setSection = setSectionMatch?.group(1)?.trim();

  if (setSection == null) return {};

  // Split by commas not inside braces or brackets
  final fieldRegex = RegExp(
      r'([A-Za-z0-9_]+)\s*=\s*({[\s\S]*?}|\[[\s\S]*?\]|"[^"]*"|[^,]+)(?=,|$)',
      caseSensitive: false);

  final matches = fieldRegex.allMatches(setSection);

  final result = <String, dynamic>{};

  for (final match in matches) {
    final field = match.group(1)!.trim();
    final rawValue = match.group(2)!.trim();

    dynamic parsedValue;
    try {
      parsedValue = jsonDecode(rawValue);
    } catch (_) {
      parsedValue = rawValue.replaceAll('"', '').trim();
    }

    result[field] = parsedValue;
  }

  return result;
}


  Future<void> upsertDocument(
  Database db,
  String docId,
  String collection,
  String reference,
  Map<String, dynamic> updatedData,
) async {

  final openCollection = await db.collection(collection, reference);
  // Try to get existing document
  final existingDoc = await openCollection?.document(docId);

  // Convert to mutable (create new if null)
  final mutableDoc = existingDoc?.toMutable() ?? MutableDocument.withId(docId);

  // Merge all key-value pairs
  updatedData.forEach((key, value) {
    mutableDoc.setValue(key: key, value);
  });

  // Save the document (insert or update)
  await openCollection?.saveDocument(mutableDoc);

  //print("✅ Document '$docId' upserted successfully!");
}

  Future<List<String>> runQueryAndSuggest(
    String dbName,
    String queryStr
  ) async {

   try {
    final db = _db[dbName];
    if (db == null) throw Exception("Database not opened");

    if (queryStr.isEmpty) {
        return [];
      }

    final query = await db.createQuery(queryStr);  
    final explanation = await query.explain();
    final newSuggestions = _analyzeExplain(explanation);

    return newSuggestions;

    } catch (e) {
      throw e.toString();
    }
  }

  Future<String> explainQuery(
    String dbName,
    String queryStr
  ) async {

   try {
    final db = _db[dbName];
    if (db == null) throw Exception("Database not opened");

    if (queryStr.isEmpty) {
        return "";
      }

    final query = await db.createQuery(queryStr);  
    final explanation = await query.explain();

    return explanation;

    } catch (e) {
      throw e.toString();
    }
  }

  List<String> _analyzeExplain(String explanation) {
    final results = <String>[];

    final jsonStart = explanation.indexOf('{');
    if (jsonStart == -1) return results;

    final jsonString = explanation.substring(jsonStart);
    final plan = jsonDecode(jsonString);

    final whereFields = <String>{};
    final orderByFields = <String>{};

    // WHERE fields
    if (plan.containsKey('WHERE')) {
      whereFields.addAll(_extractFieldsFromWhere(plan['WHERE']));
    }

    // ORDER BY fields
    if (plan.containsKey('ORDER_BY')) {
      final orderBy = plan['ORDER_BY'];
      if (orderBy is List) {
        for (final item in orderBy) {
          if (item is List && item.isNotEmpty) {
            final field = item[0];
            if (field is String && field.startsWith('.')) {
              orderByFields.add(field.substring(1));
            }
          }
        }
      }
    }

    if (whereFields.isNotEmpty) {
      if (whereFields.length == 1) {
        results.add("👉 Create a ValueIndex on `${whereFields.first}`");
      } else {
        results.add("👉 Consider a compound index on: ${whereFields.join(', ')}");
      }
    }

    if (orderByFields.isNotEmpty) {
      results.add("👉 Add an index on ORDER BY fields: ${orderByFields.join(', ')}");
    }

    if (results.isEmpty) {
      results.add("✅ No obvious indexes suggested.");
    }

    return results;
  }

  Set<String> _extractFieldsFromWhere(dynamic where) {
    final fields = <String>{};

    if (where is List && where.isNotEmpty) {
      final op = where[0];
      if (op is String) {
        if (where.length > 1) {
          final left = where[1];
          if (left is List && left.isNotEmpty) {
            final field = left[0];
            if (field is String && field.startsWith('.')) {
              fields.add(field.substring(1));
            }
          }
        }
        if (op == "AND" || op == "OR") {
          for (final sub in where.skip(1)) {
            fields.addAll(_extractFieldsFromWhere(sub));
          }
        }
      }
    }

    return fields;
  }

}
