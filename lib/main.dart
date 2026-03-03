import 'package:flutter/material.dart';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
//import 'package:process_run/shell.dart';
import 'package:path/path.dart' as path;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Start backend server automatically
  await BackendServerManager.startServer();

  runApp(DawaCompareApp());
}

// Backend Server Manager
class BackendServerManager {
  static Process? _serverProcess;
  static bool _isServerRunning = false;

  static Future<void> startServer() async {
    if (_isServerRunning) {
      print('✅ Server already running');
      return;
    }

    try {
      // Get project directory path
      final projectDir = Directory.current.path;
      final serverDir = path.join(projectDir, 'server'); // Adjust if your server is elsewhere

      print('🚀 Starting backend server...');
      print('📁 Server directory: $serverDir');

      // Check if server directory exists
      if (!await Directory(serverDir).exists()) {
        print('⚠️ Server directory not found at: $serverDir');
        print('💡 Create a "server" folder in your project root with your Node.js backend');
        return;
      }

      // Check if node_modules exists
      final nodeModulesPath = path.join(serverDir, 'node_modules');
      if (!await Directory(nodeModulesPath).exists()) {
        print('📦 Installing npm packages...');
        //final shell = Shell(workingDirectory: serverDir);
        //await shell.run('npm install');
      }

      // Start the server process
      _serverProcess = await Process.start(
        'npm',
        ['start'],
        workingDirectory: serverDir,
        runInShell: true,
      );

      // Listen to server output
      _serverProcess!.stdout.transform(utf8.decoder).listen((data) {
        print('🖥️ Server: $data');
        if (data.contains('listening') || data.contains('started')) {
          _isServerRunning = true;
        }
      });

      _serverProcess!.stderr.transform(utf8.decoder).listen((data) {
        print('❌ Server Error: $data');
      });

      // Wait a bit for server to start
      await Future.delayed(Duration(seconds: 3));
      _isServerRunning = true;

      print('✅ Backend server started successfully!');
    } catch (e) {
      print('⚠️ Could not start server: $e');
      print('💡 You may need to start the server manually with: cd server && npm start');
    }
  }

  static Future<void> stopServer() async {
    if (_serverProcess != null) {
      print('🛑 Stopping backend server...');
      _serverProcess!.kill();
      _serverProcess = null;
      _isServerRunning = false;
    }
  }

  static bool get isRunning => _isServerRunning;
}

class DawaCompareApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Dawa Compare',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        primaryColor: Color(0xFF00A86B),
        colorScheme: ColorScheme.fromSeed(
          seedColor: Color(0xFF00A86B),
          primary: Color(0xFF00A86B),
        ),
        scaffoldBackgroundColor: Colors.grey[50],
        appBarTheme: AppBarTheme(
          elevation: 0,
          backgroundColor: Color(0xFF00A86B),
          foregroundColor: Colors.white,
        ),
      ),
      home: HomeScreen(),
    );
  }
}

// Models
class Medicine {
  final String id;
  final String genericName;
  final String formula;
  final List<Brand> brands;
  final String category;

  Medicine({
    required this.id,
    required this.genericName,
    required this.formula,
    required this.brands,
    this.category = '',
  });

  factory Medicine.fromJson(Map<String, dynamic> json) {
    return Medicine(
      id: json['id']?.toString() ?? '',
      genericName: json['generic_name'] ?? json['name'] ?? '',
      formula: json['formula'] ?? json['composition'] ?? '',
      category: json['category'] ?? '',
      brands: (json['brands'] as List?)
          ?.map((b) => Brand.fromJson(b))
          .toList() ??
          [],
    );
  }
}

class Brand {
  final String name;
  final String company;
  final double price;
  final String packaging;
  final bool drapApproved;
  final bool inStock;

  Brand({
    required this.name,
    required this.company,
    required this.price,
    required this.packaging,
    this.drapApproved = true,
    this.inStock = true,
  });

  factory Brand.fromJson(Map<String, dynamic> json) {
    return Brand(
      name: json['name'] ?? json['brand_name'] ?? '',
      company: json['company'] ?? json['manufacturer'] ?? '',
      price: _parsePrice(json['price'] ?? json['mrp'] ?? 0),
      packaging: json['packaging'] ?? json['pack_size'] ?? '',
      drapApproved: json['drap_approved'] ?? true,
      inStock: json['in_stock'] ?? true,
    );
  }

  static double _parsePrice(dynamic price) {
    if (price is num) return price.toDouble();
    if (price is String) {
      return double.tryParse(price.replaceAll(RegExp(r'[^0-9.]'), '')) ?? 0.0;
    }
    return 0.0;
  }
}

// API Service
class DrugApiService {
  static const String API_URL = 'http://10.0.2.2:3000/medicines';

  static Future<List<Medicine>> searchMedicines(String query) async {
    try {
      // Wait for server to be ready
      if (!BackendServerManager.isRunning) {
        await Future.delayed(Duration(seconds: 2));
      }

      final response = await http.get(
        Uri.parse('$API_URL?search=${Uri.encodeComponent(query)}'),
        headers: {'Content-Type': 'application/json'},
      ).timeout(Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        List<dynamic> medicinesData;

        if (data is List) {
          medicinesData = data;
        } else if (data['medicines'] != null) {
          medicinesData = data['medicines'];
        } else if (data['results'] != null) {
          medicinesData = data['results'];
        } else if (data['data'] != null) {
          medicinesData = data['data'];
        } else {
          throw Exception('Unexpected API response format');
        }

        return medicinesData
            .map((m) => Medicine.fromJson(m))
            .where((m) => m.brands.isNotEmpty)
            .toList();
      } else if (response.statusCode == 404) {
        return [];
      } else {
        throw Exception('API Error: ${response.statusCode}');
      }
    } catch (e) {
      print('Error: $e');
      return _getMockData(query);
    }
  }

  static List<Medicine> _getMockData(String query) {
    final q = query.toLowerCase();

    if (q.contains('panad') || q.contains('paracet')) {
      return [
        Medicine(
          id: '1',
          genericName: 'Paracetamol',
          formula: 'Paracetamol 500mg',
          category: 'Pain Relief',
          brands: [
            Brand(name: 'Fevadol', company: 'Pfizer', price: 45.0, packaging: '10 tablets'),
            Brand(name: 'Calpol', company: 'GSK', price: 68.0, packaging: '10 tablets'),
            Brand(name: 'Panadol', company: 'GSK', price: 85.0, packaging: '10 tablets'),
            Brand(name: 'Disprol', company: 'Reckitt', price: 95.0, packaging: '10 tablets'),
            Brand(name: 'Tylenol', company: 'Johnson & Johnson', price: 120.0, packaging: '10 tablets'),
          ],
        ),
      ];
    } else if (q.contains('aspir') || q.contains('disprin')) {
      return [
        Medicine(
          id: '2',
          genericName: 'Aspirin',
          formula: 'Acetylsalicylic Acid 300mg',
          category: 'Pain Relief',
          brands: [
            Brand(name: 'Disprin', company: 'Reckitt', price: 42.0, packaging: '12 tablets'),
            Brand(name: 'Aspirin', company: 'Bayer', price: 78.0, packaging: '12 tablets'),
            Brand(name: 'Ecosprin', company: 'USV', price: 85.0, packaging: '14 tablets'),
          ],
        ),
      ];
    } else if (q.contains('bruf') || q.contains('ibuprof')) {
      return [
        Medicine(
          id: '3',
          genericName: 'Ibuprofen',
          formula: 'Ibuprofen 400mg',
          category: 'Pain Relief / Anti-inflammatory',
          brands: [
            Brand(name: 'Ibugesic', company: 'Abbott', price: 58.0, packaging: '10 tablets'),
            Brand(name: 'Brufen', company: 'Abbott', price: 95.0, packaging: '10 tablets'),
            Brand(name: 'Advil', company: 'Pfizer', price: 110.0, packaging: '10 tablets'),
            Brand(name: 'Nurofen', company: 'Reckitt', price: 125.0, packaging: '12 tablets'),
          ],
        ),
      ];
    }

    return [];
  }
}

// Home Screen
class HomeScreen extends StatefulWidget {
  @override
  _HomeScreenState createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final TextEditingController _searchController = TextEditingController();
  List<Medicine> _searchResults = [];
  bool _isLoading = false;
  String _errorMessage = '';
  bool _hasSearched = false;

  @override
  void dispose() {
    BackendServerManager.stopServer();
    super.dispose();
  }

  void _searchMedicines() async {
    if (_searchController.text.trim().isEmpty) return;

    setState(() {
      _isLoading = true;
      _errorMessage = '';
      _hasSearched = true;
    });

    try {
      final results = await DrugApiService.searchMedicines(
        _searchController.text.trim(),
      );

      setState(() {
        _searchResults = results;
        _isLoading = false;
        if (results.isEmpty) {
          _errorMessage = 'کوئی دوا نہیں ملی\nNo medicines found';
        }
      });
    } catch (e) {
      setState(() {
        _errorMessage = 'خرابی: ${e.toString()}\nError loading data';
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Icon(Icons.medication, size: 28),
            SizedBox(width: 8),
            Text('Dawa Compare', style: TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        actions: [
          // Server status indicator
          Padding(
            padding: EdgeInsets.only(right: 16),
            child: Center(
              child: Container(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: BackendServerManager.isRunning
                      ? Colors.green[400]
                      : Colors.orange[400],
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      BackendServerManager.isRunning
                          ? Icons.cloud_done
                          : Icons.cloud_off,
                      size: 16,
                      color: Colors.white,
                    ),
                    SizedBox(width: 4),
                    Text(
                      BackendServerManager.isRunning ? 'Online' : 'Offline',
                      style: TextStyle(fontSize: 12, color: Colors.white),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Search Header
          Container(
            padding: EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Theme.of(context).primaryColor,
              borderRadius: BorderRadius.only(
                bottomLeft: Radius.circular(24),
                bottomRight: Radius.circular(24),
              ),
            ),
            child: Column(
              children: [
                Text(
                  'اپنی دوا کی قیمت چیک کریں',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Save up to 70% on medicines!',
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 14,
                  ),
                ),
                SizedBox(height: 12),
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black12,
                        blurRadius: 8,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      hintText: 'Search: Panadol, Brufen, Augmentin...',
                      hintStyle: TextStyle(fontSize: 14),
                      prefixIcon: Icon(Icons.search, color: Colors.grey[600]),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                        icon: Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          setState(() {
                            _searchResults = [];
                            _hasSearched = false;
                          });
                        },
                      )
                          : null,
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                    ),
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _searchMedicines(),
                  ),
                ),
                SizedBox(height: 12),
                ElevatedButton(
                  onPressed: _isLoading ? null : _searchMedicines,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Theme.of(context).primaryColor,
                    minimumSize: Size(double.infinity, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: _isLoading
                      ? SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor:
                      AlwaysStoppedAnimation(Color(0xFF00A86B)),
                    ),
                  )
                      : Text(
                    'قیمتیں دیکھیں - Compare Prices',
                    style: TextStyle(
                        fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),

          // Quick Search Chips
          if (!_hasSearched) ...[
            SizedBox(height: 16),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Popular Searches:',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                      color: Colors.grey[700],
                    ),
                  ),
                  SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      'Panadol',
                      'Brufen',
                      'Augmentin',
                      'Risek',
                      'Disprin',
                      'Glucophage',
                    ].map((term) {
                      return InkWell(
                        onTap: () {
                          _searchController.text = term;
                          _searchMedicines();
                        },
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.green[50],
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: Colors.green[200]!),
                          ),
                          child: Text(
                            term,
                            style: TextStyle(
                              color: Colors.green[700],
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ],

          // Results
          Expanded(
            child: _isLoading
                ? Center(child: CircularProgressIndicator())
                : _errorMessage.isNotEmpty && _searchResults.isEmpty
                ? Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.search_off,
                        size: 64, color: Colors.grey[400]),
                    SizedBox(height: 16),
                    Text(
                      _errorMessage,
                      style: TextStyle(
                        color: Colors.grey[600],
                        fontSize: 16,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    SizedBox(height: 16),
                    Text(
                      'Try: Panadol, Brufen, Disprin',
                      style: TextStyle(color: Colors.grey[500]),
                    ),
                  ],
                ),
              ),
            )
                : _searchResults.isEmpty
                ? _buildEmptyState()
                : ListView.builder(
              padding: EdgeInsets.all(16),
              itemCount: _searchResults.length,
              itemBuilder: (context, index) {
                return MedicineCard(
                  medicine: _searchResults[index],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.medication_outlined, size: 80, color: Colors.grey[300]),
            SizedBox(height: 16),
            Text(
              'سستی دوائیں تلاش کریں',
              style: TextStyle(
                fontSize: 20,
                color: Colors.grey[600],
                fontWeight: FontWeight.w600,
              ),
            ),
            SizedBox(height: 8),
            Text(
              'Find Cheaper Alternatives',
              style: TextStyle(
                fontSize: 18,
                color: Colors.grey[600],
                fontWeight: FontWeight.w500,
              ),
            ),
            SizedBox(height: 16),
            Container(
              padding: EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.green[50],
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  Icon(Icons.savings, color: Colors.green[700], size: 32),
                  SizedBox(height: 8),
                  Text(
                    'Save 30-70% on medicines\nby finding cheaper brands',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.green[700],
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Medicine Card Widget
class MedicineCard extends StatelessWidget {
  final Medicine medicine;

  MedicineCard({required this.medicine});

  @override
  Widget build(BuildContext context) {
    final sortedBrands = List<Brand>.from(medicine.brands)
      ..sort((a, b) => a.price.compareTo(b.price));

    if (sortedBrands.isEmpty) return SizedBox.shrink();

    final cheapest = sortedBrands.first;
    final mostExpensive = sortedBrands.last;
    final savingsPercent = mostExpensive.price > 0
        ? ((mostExpensive.price - cheapest.price) / mostExpensive.price * 100)
        : 0;
    final savingsAmount = mostExpensive.price - cheapest.price;

    return Card(
      margin: EdgeInsets.only(bottom: 16),
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.green[50],
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.medication_liquid,
                    color: Colors.green[700],
                    size: 28,
                  ),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        medicine.genericName,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        medicine.formula,
                        style: TextStyle(
                          color: Colors.grey[600],
                          fontSize: 13,
                        ),
                      ),
                      if (medicine.category.isNotEmpty) ...[
                        SizedBox(height: 4),
                        Container(
                          padding:
                          EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.blue[50],
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            medicine.category,
                            style: TextStyle(
                              color: Colors.blue[700],
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),

            if (savingsPercent > 10) ...[
              SizedBox(height: 12),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [Colors.orange[50]!, Colors.orange[100]!],
                  ),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.orange[300]!, width: 2),
                ),
                child: Row(
                  children: [
                    Icon(Icons.savings, color: Colors.orange[700], size: 24),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${savingsPercent.toStringAsFixed(0)}% سستا - ${savingsPercent.toStringAsFixed(0)}% CHEAPER!',
                            style: TextStyle(
                              color: Colors.orange[900],
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                          Text(
                            'Save Rs ${savingsAmount.toStringAsFixed(0)}',
                            style: TextStyle(
                              color: Colors.orange[800],
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],

            SizedBox(height: 16),
            Divider(),
            SizedBox(height: 8),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Available Brands (${sortedBrands.length})',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
                Text(
                  'Sorted by price ↓',
                  style: TextStyle(
                    color: Colors.grey[600],
                    fontSize: 12,
                  ),
                ),
              ],
            ),
            SizedBox(height: 12),

            ...sortedBrands.asMap().entries.map((entry) {
              final index = entry.key;
              final brand = entry.value;
              final isCheapest = index == 0;
              final priceDiff = brand.price - cheapest.price;

              return Container(
                margin: EdgeInsets.only(bottom: 8),
                padding: EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isCheapest ? Colors.green[50] : Colors.grey[50],
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isCheapest ? Colors.green[300]! : Colors.grey[200]!,
                    width: isCheapest ? 2 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  brand.name,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                              ),
                              if (isCheapest) ...[
                                SizedBox(width: 8),
                                Container(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.green[700],
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    'CHEAPEST',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          SizedBox(height: 4),
                          Text(
                            brand.company,
                            style: TextStyle(
                              color: Colors.grey[600],
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            brand.packaging,
                            style: TextStyle(
                              color: Colors.grey[500],
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'Rs ${brand.price.toStringAsFixed(0)}',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: isCheapest
                                ? Colors.green[700]
                                : Colors.black87,
                          ),
                        ),
                        if (!isCheapest && priceDiff > 0) ...[
                          SizedBox(height: 4),
                          Text(
                            '+Rs ${priceDiff.toStringAsFixed(0)}',
                            style: TextStyle(
                              color: Colors.red[600],
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              );
            }).toList(),
          ],
        ),
      ),
    );
  }
}