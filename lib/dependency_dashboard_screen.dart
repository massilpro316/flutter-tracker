import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:yaml/yaml.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

class DependencyDashboardScreen extends StatefulWidget {
  const DependencyDashboardScreen({super.key});

  @override
  State<DependencyDashboardScreen> createState() => _DependencyDashboardScreenState();
}

class _DependencyDashboardScreenState extends State<DependencyDashboardScreen> {
  final supabase = Supabase.instance.client;
  String? selectedProjectId;
  String searchQuery = '';
  String projectSearchQuery = '';
  String? filterStatus;

  Future<void> _showAddProjectDialog() async {
    final TextEditingController nameController = TextEditingController();
    return showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Add New Project'),
          content: TextField(
            controller: nameController,
            decoration: const InputDecoration(
              labelText: 'Project Name',
              hintText: 'Enter project name',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                final projectName = nameController.text.trim();
                if (projectName.isNotEmpty) {
                  Navigator.of(context).pop();
                  _uploadAndParseYaml(projectName);
                }
              },
              child: const Text('Select pubspec.yaml'),
            ),
          ],
        );
      },
    );
  }


  Future<void> _uploadAndParseYaml(String typedProjectName) async {
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['yaml'],
        withData: true,
      );

      if (result != null && result.files.single.bytes != null) {
        String yamlString = utf8.decode(result.files.single.bytes!);
        final doc = loadYaml(yamlString);
        final dependencies = doc['dependencies'] as YamlMap?;

        if (dependencies != null) {
          // Insert into projects table
          final projectResponse = await supabase
              .from('projects')
              .insert({'name': typedProjectName})
              .select('id')
              .single();

          final projectId = projectResponse['id'];

          // Insert dependencies
          List<Map<String, dynamic>> depList = [];
          for (var key in dependencies.keys) {
            String version = dependencies[key].toString();
            depList.add({
              'project_id': projectId,
              'package_name': key.toString(),
              'version': version,
              'health_status': 'unknown',
            });
          }

          await supabase.from('project_dependencies').insert(depList);
          
          // Trigger the edge function to scan the packages immediately
          try {
            await supabase.functions.invoke('scan-packages');
          } catch (e) {
            print("Edge function invoke error: $e");
          }
          
          setState(() {
            selectedProjectId = projectId.toString();
          });

          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Dependencies parsed and uploaded successfully!')),
            );
          }
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
    }
  }

  String _timeAgo(String? isoDateStr) {
    if (isoDateStr == null || isoDateStr.isEmpty) return 'N/A';
    try {
      final date = DateTime.parse(isoDateStr);
      final now = DateTime.now();
      final diff = now.difference(date);
      
      if (diff.inDays >= 365) {
        final years = (diff.inDays / 365).floor();
        return '$years year${years > 1 ? 's' : ''} ago';
      } else if (diff.inDays >= 30) {
        final months = (diff.inDays / 30).floor();
        return '$months month${months > 1 ? 's' : ''} ago';
      } else if (diff.inDays > 0) {
        return '${diff.inDays} day${diff.inDays > 1 ? 's' : ''} ago';
      } else if (diff.inHours > 0) {
        return '${diff.inHours} hour${diff.inHours > 1 ? 's' : ''} ago';
      } else if (diff.inMinutes > 0) {
        return '${diff.inMinutes} minute${diff.inMinutes > 1 ? 's' : ''} ago';
      } else {
        return 'Just now';
      }
    } catch (_) {
      return 'N/A';
    }
  }

  Widget _buildHealthChip(String status) {
    Color color;
    switch (status.toLowerCase()) {
      case 'up_to_date':
      case 'up to date':
        color = Colors.green;
        break;
      case 'minor':
      case 'breaking':
      case 'outdated':
        color = Colors.orange;
        break;
      case 'discontinued':
      case 'deprecated':
        color = Colors.red;
        break;
      default:
        color = Colors.grey;
    }
    return Chip(
      label: Text(
        status.toUpperCase(),
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
          fontSize: 12,
        ),
      ),
      backgroundColor: color,
      side: BorderSide.none,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dependency Dashboard', style: TextStyle(fontWeight: FontWeight.w600)),
        centerTitle: true,
        elevation: 2,
        shadowColor: colorScheme.shadow,
        backgroundColor: colorScheme.surface,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddProjectDialog,
        icon: const Icon(Icons.add),
        label: const Text('Add New Project'),
      ),
      body: SelectionArea(
        child: Row(
        children: [
          // Sidebar
          Container(
            width: 250,
            decoration: BoxDecoration(
              border: Border(right: BorderSide(color: colorScheme.outlineVariant)),
            ),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: TextField(
                    decoration: InputDecoration(
                      hintText: 'Search projects...',
                      prefixIcon: const Icon(Icons.search, size: 20),
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    onChanged: (value) {
                      setState(() {
                        projectSearchQuery = value;
                      });
                    },
                  ),
                ),
                Expanded(
                  child: StreamBuilder<List<Map<String, dynamic>>>(
                    stream: supabase.from('projects').stream(primaryKey: ['id']),
                    builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return const Center(child: Text('Error loading projects'));
                }
                    final projects = (snapshot.data ?? []).where((p) {
                      final pName = (p['name']?.toString() ?? '').toLowerCase();
                      return pName.contains(projectSearchQuery.toLowerCase());
                    }).toList();
                    if (projects.isEmpty) {
                      return const Center(child: Text('No projects found'));
                    }
                return ListView.builder(
                  itemCount: projects.length,
                  itemBuilder: (context, index) {
                    final project = projects[index];
                    final projectId = project['id'].toString();
                    final isSelected = selectedProjectId == projectId;
                    return ListTile(
                      title: Text(project['name']?.toString() ?? 'Unnamed Project'),
                      selected: isSelected,
                      selectedTileColor: colorScheme.primaryContainer,
                      onTap: () {
                        setState(() {
                          selectedProjectId = projectId;
                        });
                      },
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    ),
          // Main content
          Expanded(
            child: selectedProjectId == null
                ? Center(
                    child: Text('Select a project from the sidebar',
                        style: Theme.of(context).textTheme.titleLarge),
                  )
                : StreamBuilder<List<Map<String, dynamic>>>(
                    stream: supabase
                        .from('project_dependencies')
                        .stream(primaryKey: ['id'])
                        .eq('project_id', selectedProjectId!),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      if (snapshot.hasError) {
                        return Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.error_outline, color: colorScheme.error, size: 48),
                              const SizedBox(height: 16),
                              Text('Error loading dependencies', style: Theme.of(context).textTheme.titleLarge),
                              const SizedBox(height: 8),
                              Text('${snapshot.error}', style: Theme.of(context).textTheme.bodyMedium),
                            ],
                          ),
                        );
                      }

                      final data = snapshot.data ?? [];
                      if (data.isEmpty) {
                        return Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.inventory_2_outlined, size: 64, color: colorScheme.primary.withOpacity(0.5)),
                              const SizedBox(height: 16),
                              Text('No dependencies found', style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: colorScheme.onSurface)),
                            ],
                          ),
                        );
                      }

                      final filteredData = data.where((item) {
                        final packageName = (item['package_name']?.toString() ?? '').toLowerCase();
                        final matchesSearch = packageName.contains(searchQuery.toLowerCase());
                        final status = item['health_status']?.toString() ?? 'unknown';
                        final matchesStatus = filterStatus == null || filterStatus == 'All' || status == filterStatus;
                        return matchesSearch && matchesStatus;
                      }).toList();

                      return ListView(
                        padding: const EdgeInsets.all(24),
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(bottom: 16.0),
                            child: Wrap(
                              spacing: 16.0,
                              runSpacing: 16.0,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                SizedBox(
                                  width: 300,
                                  child: TextField(
                                    decoration: InputDecoration(
                                      hintText: 'Search packages...',
                                      prefixIcon: const Icon(Icons.search),
                                      suffixIcon: searchQuery.isNotEmpty
                                          ? IconButton(
                                              icon: const Icon(Icons.clear),
                                              onPressed: () {
                                                setState(() {
                                                  searchQuery = '';
                                                });
                                              },
                                            )
                                          : null,
                                      border: OutlineInputBorder(
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                    ),
                                    onChanged: (value) {
                                      setState(() {
                                        searchQuery = value;
                                      });
                                    },
                                  ),
                                ),
                                DropdownMenu<String>(
                                  initialSelection: filterStatus ?? 'All',
                                  label: const Text('Health Status'),
                                  dropdownMenuEntries: const [
                                    DropdownMenuEntry(value: 'All', label: 'All'),
                                    DropdownMenuEntry(value: 'up_to_date', label: 'Up to date'),
                                    DropdownMenuEntry(value: 'minor', label: 'Minor'),
                                    DropdownMenuEntry(value: 'breaking', label: 'Breaking'),
                                    DropdownMenuEntry(value: 'outdated', label: 'Outdated'),
                                    DropdownMenuEntry(value: 'discontinued', label: 'Discontinued'),
                                    DropdownMenuEntry(value: 'deprecated', label: 'Deprecated'),
                                    DropdownMenuEntry(value: 'unknown', label: 'Unknown'),
                                  ],
                                  onSelected: (String? value) {
                                    setState(() {
                                      filterStatus = value == 'All' ? null : value;
                                    });
                                  },
                                ),
                              ],
                            ),
                          ),
                          Card(
                            elevation: 4,
                            shadowColor: colorScheme.shadow.withOpacity(0.2),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            clipBehavior: Clip.antiAlias,
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: DataTable(
                                dataRowMinHeight: 60,
                                dataRowMaxHeight: 60,
                                columns: const [
                                  DataColumn(label: Text('Package Name', style: TextStyle(fontWeight: FontWeight.bold))),
                                  DataColumn(label: Text('Version', style: TextStyle(fontWeight: FontWeight.bold))),
                                  DataColumn(label: Text('Health Status', style: TextStyle(fontWeight: FontWeight.bold))),
                                  DataColumn(label: Text('Pub Points', style: TextStyle(fontWeight: FontWeight.bold))),
                                  DataColumn(label: Text('Likes', style: TextStyle(fontWeight: FontWeight.bold))),
                                  DataColumn(label: Text('Last Updated', style: TextStyle(fontWeight: FontWeight.bold))),
                                  DataColumn(label: Text('Platforms', style: TextStyle(fontWeight: FontWeight.bold))),
                                ],
                                rows: filteredData.map((item) {
                                  final platforms = item['supported_platforms'];
                                  final platformsStr = platforms != null && platforms is List ? platforms.join(', ') : 'N/A';
                                  final lastPublished = item['last_published']?.toString();
                                  final dateStr = _timeAgo(lastPublished);
                                  return DataRow(cells: [
                                    DataCell(
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(item['package_name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w500)),
                                          if (item['is_flutter_favorite'] == true) ...[
                                            const SizedBox(width: 4),
                                            const Icon(Icons.verified, color: Color(0xFF1EBBFD), size: 16),
                                          ],
                                          const SizedBox(width: 4),
                                          InkWell(
                                            onTap: () async {
                                              final pkgName = item['package_name']?.toString();
                                              if (pkgName != null && pkgName.isNotEmpty) {
                                                final url = Uri.parse('https://pub.dev/packages/$pkgName');
                                                if (await canLaunchUrl(url)) {
                                                  await launchUrl(url);
                                                }
                                              }
                                            },
                                            child: const Icon(Icons.open_in_new, size: 16, color: Colors.grey),
                                          ),
                                        ],
                                      ),
                                    ),
                                    DataCell(Text(item['version']?.toString() ?? '')),
                                    DataCell(
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          _buildHealthChip(item['health_status']?.toString() ?? 'unknown'),
                                          if (item['health_status'] != 'up_to_date' && item['health_status'] != 'unknown') ...[
                                            const SizedBox(width: 4),
                                            TextButton.icon(
                                              icon: const Icon(Icons.open_in_new, size: 16),
                                              label: const Text('Changelog', style: TextStyle(fontWeight: FontWeight.bold)),
                                              style: TextButton.styleFrom(
                                                foregroundColor: const Color(0xFF1EBBFD),
                                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                                minimumSize: Size.zero,
                                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                              ),
                                              onPressed: () async {
                                                final pkgName = item['package_name']?.toString();
                                                if (pkgName != null && pkgName.isNotEmpty) {
                                                  final url = Uri.parse('https://pub.dev/packages/$pkgName/changelog');
                                                  if (await canLaunchUrl(url)) {
                                                    await launchUrl(url);
                                                  }
                                                }
                                              },
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    DataCell(Text(item['pub_points'] != null ? '${item['pub_points']} / 140' : 'N/A')),
                                    DataCell(Text(item['likes'] != null ? '👍 ${item['likes']}' : 'N/A')),
                                    DataCell(Text(dateStr)),
                                    DataCell(Text(platformsStr)),
                                  ]);
                                }).toList(),
                              ),
                            ),
                          ),
                          const SizedBox(height: 80),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
      ),
    );
  }
}
