import 'package:flutter/material.dart';
import 'package:gemini/ssh.dart';
import 'package:gemini/tour.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:convert';
import 'dart:io';
import 'package:permission_handler/permission_handler.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

Future main() async {
  await dotenv.load(fileName: ".env");
  runApp(const GeminiKMLApp());
}

class GeminiKMLApp extends StatelessWidget {
  const GeminiKMLApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2C3E50),
          primary: const Color(0xFF2C3E50),
          secondary: const Color(0xFF3498DB),
          brightness: Brightness.light,
        ),
        useMaterial3: true,
        cardTheme: CardTheme(
          elevation: 4,
          shadowColor: Colors.black12,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            elevation: 2,
            backgroundColor: const Color(0xFF3498DB),
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
        ),
      ),
      home: SSHConfigScreen(),
    );
  }
}

class KMLGeneratorScreen extends StatefulWidget {
  const KMLGeneratorScreen({super.key});

  @override
  State<KMLGeneratorScreen> createState() => _KMLGeneratorScreenState();
}

class _KMLGeneratorScreenState extends State<KMLGeneratorScreen> {
  final stt.SpeechToText _speech = stt.SpeechToText();
  final FlutterTts _flutterTts = FlutterTts();
  bool _isListening = false;
  String _recognizedText = '';
  String _responseText = '';
  String _kmlContent = '';
  bool _isProcessing = false;

  // Add new controller for text field
  final TextEditingController _textController = TextEditingController();

  final List<String> _predefinedQueries = [
    "What's the London population?",
    "Show me the Eiffel Tower location.",
    "What are the major landmarks in New York City?",
    "Show population density of Tokyo.",
    "Map the Great Barrier Reef.",
    "Where are all the national parks in California?",
    "Show me Mount Everest and surrounding peaks.",
    "What's the area of the Amazon Rainforest?",
    "Map the Nile River from source to mouth.",
    "Show me the top 10 most populated cities in the world.",
    "What are the major oil fields in Texas?",
    "Map the Ring of Fire volcanoes.",
    "Show me the boundaries of Yellowstone National Park.",
    "What's the size of Lake Victoria?",
    "Map the historical districts of Rome.",
    "Show me the Great Wall of China.",
    "What are the major airports in Germany?",
    "Show me the Serengeti migration routes.",
    "Map the wine regions of France.",
    "What are the highest mountains in each continent?",
    "Show me the major coral reefs of the world.",
    "Map the historical trading routes of the Silk Road.",
    "What's the population distribution of India?",
    "Show me the major tech hubs in the United States.",
  ];

  bool _isInTourMode = false;
  int _currentPhotoIndex = 0;
  List<String> _tourPhotos = [];
  String _tourDescription = '';

  @override
  void initState() {
    super.initState();
    _initializeSpeech();
    _initializeTTS();
  }

  // Update the _initializeSpeech method
  void _initializeSpeech() async {
    try {
      bool available = await _speech.initialize(
        onStatus: (status) {
          print("Speech recognition status: $status");
          if (status == 'done') {
            setState(() {
              _isListening = false;
            });
          }
        },
        onError: (errorNotification) {
          print("Speech recognition error: $errorNotification");
          setState(() {
            _isListening = false;
          });
          _handleError(
            "Speech recognition error: ${errorNotification.errorMsg}",
          );
        },
        debugLogging: true, // Add this for debugging
      );
      print("Speech recognition available: $available");
    } catch (e) {
      print("Speech initialization error: $e");
      _handleError("Failed to initialize speech recognition");
    }
  }

  void _initializeTTS() async {
    await _flutterTts.setLanguage("en-US");
    await _flutterTts.setPitch(1.0);
    await _flutterTts.setSpeechRate(0.5);
  }

  void _toggleListening() {
    if (!_isListening) {
      _startListening();
    } else {
      _stopListening();
    }
  }

  // Update the _startListening method
  void _startListening() async {
    try {
      bool available = await _speech.initialize();
      if (!available) {
        _handleError("Speech recognition not available on this device");
        return;
      }

      // Request microphone permission
      if (await Permission.microphone.request().isGranted) {
        setState(() {
          _isListening = true;
          // Don't clear the text here
        });

        await _speech.listen(
          onResult: (result) {
            setState(() {
              _textController.text = result.recognizedWords;
              // Only update recognizedText when speech is complete
              if (result.finalResult) {
                _recognizedText = result.recognizedWords;
              }
            });
          },
          listenFor: const Duration(seconds: 30),
          pauseFor: const Duration(seconds: 3),
          partialResults: true,
          cancelOnError: true,
          listenMode: stt.ListenMode.deviceDefault,
        );
      } else {
        _handleError("Microphone permission denied");
      }
    } catch (e) {
      print("Error starting speech recognition: $e");
      _handleError("Failed to start listening: $e");
      setState(() {
        _isListening = false;
      });
    }
  }

  // Update the _stopListening method
  void _stopListening() async {
    try {
      await _speech.stop();
      setState(() {
        _isListening = false;
      });

      if (_recognizedText.isNotEmpty) {
        _processQuery(_recognizedText);
      }
    } catch (e) {
      print("Error stopping speech recognition: $e");
      _handleError("Failed to stop listening");
    }
  }

  // Add this method to handle errors consistently
  void _handleError(String errorMessage) {
    setState(() {
      // Clear previous content
      _recognizedText = '';
      _responseText = '';
      _kmlContent = '';
      _textController.clear();
    });

    // Show error message
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(errorMessage),
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  // Update the _processQuery method error handling
  Future<void> _processQuery(String query) async {
    setState(() {
      _isProcessing = true;
    });

    try {
      // Make API request to Gemini
      final response = await http.post(
        Uri.parse(
          'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent?key=${dotenv.env['api']}',
        ),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'contents': [
            {
              'parts': [
                {
                  'text': '''
                  Generate a KML response for the following query: "$query".
                  The KML should include:
                  1. Geographic data relevant to the query (coordinates, boundaries, etc.)
                  2. Placemarks with descriptive balloons containing relevant information
                  3. Proper styling for visual appeal
                  Format your response as valid KML that can be directly used in mapping applications.
                  Also provide a short summary of what this KML contains.
                  ''',
                },
              ],
            },
          ],
        }),
      );

      if (response.statusCode == 200) {
        final Map<String, dynamic> data = jsonDecode(response.body);
        final String generatedText =
            data['candidates'][0]['content']['parts'][0]['text'];

        // Extract KML and summary from the generated response
        final kmlPattern = RegExp(r'```xml\s*([\s\S]*?)\s*```');
        final kmlMatch = kmlPattern.firstMatch(generatedText);

        if (kmlMatch != null) {
          final kml = kmlMatch.group(1)!;

          // Extract summary (text before or after the KML block)
          String summary =
              generatedText.replaceAll(kmlMatch.group(0)!, '').trim();

          setState(() {
            _kmlContent = kml;
            _responseText = summary;
          });

          // Save and send KML
          await _saveAndSendKML(kml);

          // Read out the summary
          await _flutterTts.speak(summary);
        } else {
          setState(() {
            _responseText =
                "Couldn't extract KML from the response. Raw response: $generatedText";
          });
        }

        // Check if response contains tour data
        if (data['candidates'][0]['content']['parts'][0]['tourData'] != null) {
          final tourData =
              data['candidates'][0]['content']['parts'][0]['tourData'];
          _startTour(
            List<String>.from(tourData['photos']),
            tourData['description'],
          );
        }
      } else {
        _handleError("Server error: ${response.statusCode}");
      }
    } catch (e) {
      _handleError("Error processing query: $e");
    } finally {
      setState(() {
        _isProcessing = false;
      });
    }
  }

  Future<void> _saveAndSendKML(String kml) async {
    try {
      // Save KML file
      final directory = await getApplicationDocumentsDirectory();
      final file = File('${directory.path}/gemini_response.kml');
      await file.writeAsString(kml);

      // Send to rig with hardcoded endpoint
      final response = await http.post(
        Uri.parse('YOUR_RIG_ENDPOINT_URL_HERE'),
        headers: {'Content-Type': 'application/vnd.google-earth.kml+xml'},
        body: kml,
      );

      if (response.statusCode == 200 || response.statusCode == 202) {
        _showMessage('KML sent to rig successfully');
      } else {
        _showMessage('Failed to send KML to rig: ${response.statusCode}');
      }
    } catch (e) {
      _showMessage('Error saving or sending KML: $e');
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  // Add tour-related methods
  void _startTour(List<String> photos, String description) {
    setState(() {
      _isInTourMode = true;
      _tourPhotos = photos;
      _tourDescription = description;
      _currentPhotoIndex = 0;
    });
  }

  void _endTour() {
    setState(() {
      _isInTourMode = false;
      _tourPhotos.clear();
      _tourDescription = '';
      _currentPhotoIndex = 0;
    });
  }

  // Update the build method to handle tour mode
  @override
  Widget build(BuildContext context) {
    if (_isInTourMode) {
      return TourView(
        description: _tourDescription,
        onAskQuestion: (question) => _processQuery(question),
        // onEndTour: _endTour,
      );
    }
    return WillPopScope(
      onWillPop: () async {
        if (_isInTourMode) {
          _endTour();
          return false;
        }
        if (_isProcessing || _isListening) {
          if (_isListening) {
            _speech.stop();
          }
          setState(() {
            _isListening = false;
            _isProcessing = false;
            _recognizedText = '';
            _responseText = '';
            _kmlContent = '';
            _textController.clear();
          });
          return false; // Don't exit app, just clear state
        }
        return true; // Allow app to exit
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isInTourMode ? 'Virtual Tour' : 'LG KML Generator'),
          centerTitle: true,
          backgroundColor: Theme.of(context).colorScheme.primary,
          foregroundColor: Colors.white,
          elevation: 0,
          leading:
              _isInTourMode
                  ? IconButton(
                    icon: const Icon(Icons.arrow_back),
                    onPressed: _endTour,
                  )
                  : null,
        ),
        body: _isInTourMode ? _buildTourView() : _buildMainView(),
        floatingActionButton: _buildFloatingActionButton(),
      ),
    );
  }

  // Add tour view widget
  Widget _buildTourView() {
    return Column(
      children: [
        Expanded(
          child: GestureDetector(
            onHorizontalDragEnd: (details) {
              if (details.primaryVelocity! > 0 && _currentPhotoIndex > 0) {
                // Swipe right - previous photo
                setState(() {
                  _currentPhotoIndex--;
                });
              } else if (details.primaryVelocity! < 0 &&
                  _currentPhotoIndex < _tourPhotos.length - 1) {
                // Swipe left - next photo
                setState(() {
                  _currentPhotoIndex++;
                });
              }
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Photo display
                Image.network(
                  _tourPhotos[_currentPhotoIndex],
                  fit: BoxFit.cover,
                ),
                // Navigation arrows
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 16,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      if (_currentPhotoIndex > 0)
                        IconButton(
                          icon: const Icon(Icons.arrow_back_ios),
                          onPressed: () {
                            setState(() {
                              _currentPhotoIndex--;
                            });
                          },
                          color: Colors.white,
                        ),
                      Text(
                        '${_currentPhotoIndex + 1}/${_tourPhotos.length}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (_currentPhotoIndex < _tourPhotos.length - 1)
                        IconButton(
                          icon: const Icon(Icons.arrow_forward_ios),
                          onPressed: () {
                            setState(() {
                              _currentPhotoIndex++;
                            });
                          },
                          color: Colors.white,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        // Description panel
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.1),
                blurRadius: 10,
                offset: const Offset(0, -5),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'About this location',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                _tourDescription,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  ElevatedButton.icon(
                    onPressed: () {
                      // Implement speak description
                      _flutterTts.speak(_tourDescription);
                    },
                    icon: const Icon(Icons.volume_up),
                    label: const Text('Listen'),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    onPressed: () {
                      // Implement ask about location
                      _showAskDialog();
                    },
                    icon: const Icon(Icons.question_answer),
                    label: const Text('Ask about this place'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _showAskDialog() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder:
          (context) => Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              MediaQuery.of(context).viewInsets.bottom + 16,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: _textController,
                  decoration: const InputDecoration(
                    hintText: 'Ask anything about this location...',
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (value) {
                    if (value.isNotEmpty) {
                      Navigator.pop(context);
                      _processQuery(value);
                    }
                  },
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 12),
                    ElevatedButton.icon(
                      onPressed: () {
                        if (_textController.text.isNotEmpty) {
                          Navigator.pop(context);
                          _processQuery(_textController.text);
                        }
                      },
                      icon: const Icon(Icons.send),
                      label: const Text('Ask'),
                    ),
                  ],
                ),
              ],
            ),
          ),
    );
  }

  // Rename existing build method content
  Widget _buildMainView() {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            child: Column(
              children: [
                _buildCenteredMic(),
                const SizedBox(height: 24),
                _buildQueryInput(), // Always show the text field
                if (_responseText.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _buildInfoCard(
                    'Response',
                    _responseText,
                    Icons.description_rounded,
                  ),
                ],
                if (_kmlContent.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _buildKMLCard(),
                ],
              ],
            ),
          ),
        ),
        _buildBottomSection(),
      ],
    );
  }

  Widget _buildCenteredMic() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const SizedBox(height: 100),
        GestureDetector(
          onTap: _isProcessing ? null : _toggleListening,
          child: Container(
            width: 120,
            height: 120,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color:
                  _isListening
                      ? Colors.redAccent
                      : Theme.of(context).colorScheme.secondary,
              boxShadow: [
                BoxShadow(
                  color: (_isListening
                          ? Colors.redAccent
                          : Theme.of(context).colorScheme.secondary)
                      .withOpacity(0.3),
                  blurRadius: 20,
                  spreadRadius: 5,
                ),
              ],
            ),
            child: Icon(
              _isListening ? Icons.stop_rounded : Icons.mic_rounded,
              size: 48,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 24),
        Text(
          _isListening ? 'Listening...' : 'Tap to speak',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: Theme.of(context).colorScheme.secondary,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _buildStatusCard() {
    return Card(
      child: Container(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.secondary.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                _isListening ? Icons.mic_rounded : Icons.mic_none_rounded,
                color: Theme.of(context).colorScheme.secondary,
                size: 24,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _isListening ? 'Listening...' : 'Ready to Listen',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _isListening
                        ? 'Tap stop when finished speaking'
                        : 'Tap the microphone button to start',
                    style: Theme.of(
                      context,
                    ).textTheme.bodyMedium?.copyWith(color: Colors.grey[600]),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoCard(String title, String content, IconData icon) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 22, color: const Color(0xFF1F67DD)),
                const SizedBox(width: 12),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF1F67DD),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(content, style: const TextStyle(fontSize: 16, height: 1.5)),
          ],
        ),
      ),
    );
  }

  Widget _buildKMLCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.code_rounded,
                      size: 22,
                      color: Color(0xFF1F67DD),
                    ),
                    const SizedBox(width: 12),
                    const Text(
                      'KML Generated:',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF1F67DD),
                      ),
                    ),
                  ],
                ),
                IconButton(
                  icon: const Icon(Icons.copy_rounded),
                  onPressed: () => _copyToClipboard(_kmlContent),
                  tooltip: 'Copy KML',
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF1F67DD).withOpacity(0.05),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _kmlContent.length > 300
                    ? '${_kmlContent.substring(0, 300)}...'
                    : _kmlContent,
                style: const TextStyle(
                  fontFamily: 'RobotoMono',
                  fontSize: 14,
                  height: 1.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPredefinedQueriesSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4),
          child: Row(
            children: [
              const Icon(
                Icons.lightbulb_outline_rounded,
                size: 22,
                color: Color(0xFF1F67DD),
              ),
              const SizedBox(width: 12),
              const Text(
                'Suggested queries',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF1F67DD),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            childAspectRatio: 2.5,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
          ),
          itemCount:
              _predefinedQueries.length > 6 ? 6 : _predefinedQueries.length,
          itemBuilder: (context, index) {
            return ElevatedButton(
              onPressed:
                  _isProcessing
                      ? null
                      : () => _processQuery(_predefinedQueries[index]),
              child: Text(
                _predefinedQueries[index],
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14),
              ),
            );
          },
        ),
      ],
    );
  }

  void _copyToClipboard(String text) {
    // This would use a clipboard package in a real implementation
    _showMessage('KML copied to clipboard');
  }

  Widget _buildBottomSection() {
    if (_recognizedText.isEmpty && _responseText.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 10,
              offset: const Offset(0, -5),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 12),
              child: Text(
                'Suggested queries',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
            SizedBox(
              height: 200, // Increased height for more suggestions
              child: ListView.separated(
                padding: const EdgeInsets.only(bottom: 8),
                itemCount: 10, // Show 10 suggestions
                separatorBuilder: (context, index) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  return InkWell(
                    onTap:
                        _isProcessing
                            ? null
                            : () {
                              _textController.text = _predefinedQueries[index];
                              _processQuery(_predefinedQueries[index]);
                            },
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: Theme.of(
                          context,
                        ).colorScheme.secondary.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _predefinedQueries[index],
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.secondary,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      );
    }
    return const SizedBox.shrink(); // Return empty widget when there's content
  }

  Widget _buildQueryInput() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(
          color: Theme.of(context).colorScheme.primary.withOpacity(0.2),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: _textController,
              decoration: const InputDecoration(
                hintText: 'Type or speak your query...',
                border: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(vertical: 16),
              ),
              onSubmitted: (value) {
                if (value.isNotEmpty) {
                  _processQuery(value);
                }
              },
            ),
          ),
          IconButton(
            icon: const Icon(Icons.send_rounded),
            onPressed: () {
              if (_textController.text.isNotEmpty) {
                _processQuery(_textController.text);
              }
            },
            color: Theme.of(context).colorScheme.primary,
          ),
        ],
      ),
    );
  }

  Widget _buildFloatingActionButton() {
    return FloatingActionButton.extended(
      onPressed: _isProcessing ? null : _toggleListening,
      backgroundColor:
          _isListening
              ? Colors.redAccent
              : Theme.of(context).colorScheme.secondary,
      icon: Icon(
        _isListening ? Icons.stop_rounded : Icons.mic_rounded,
        color: Colors.white,
      ),
      label: Text(
        _isListening ? 'Stop' : 'Speak',
        style: const TextStyle(color: Colors.white),
      ),
    );
  }

  @override
  void dispose() {
    _textController.dispose();
    _speech.cancel();
    _flutterTts.stop();
    super.dispose();
  }
}
