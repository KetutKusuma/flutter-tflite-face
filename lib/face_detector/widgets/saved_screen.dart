import 'dart:io';
import 'package:coba_tf/face_detector/models/save_face_model.dart';
import 'package:coba_tf/face_detector/service/face_storage_service.dart';
import 'package:flutter/material.dart';


class SavedFacesScreen extends StatefulWidget {
  const SavedFacesScreen({super.key});

  @override
  State<SavedFacesScreen> createState() => _SavedFacesScreenState();
}

class _SavedFacesScreenState extends State<SavedFacesScreen> {
  final FaceStorageService _storageService = FaceStorageService();
  late Future<List<SavedFace>> _facesFuture;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    setState(() {
      _facesFuture = _storageService.getAllFaces();
    });
  }

  Future<void> _deleteFace(SavedFace face) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Hapus Wajah',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
        content: Text(
          'Hapus wajah "${face.name}"? Tindakan ini tidak dapat dibatalkan.',
          style: TextStyle(color: Colors.white.withOpacity(0.6), fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Batal',
                style: TextStyle(color: Colors.white.withOpacity(0.5))),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus',
                style: TextStyle(
                    color: Color(0xFFFF5252), fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _storageService.deleteFace(face.id);
      _reload();
    }
  }

  Future<void> _renameFace(SavedFace face) async {
    final controller = TextEditingController(text: face.name);
    final newName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Ubah Nama',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
        content: Container(
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.05),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: const Color(0xFF6C63FF).withOpacity(0.3)),
          ),
          child: TextField(
            controller: controller,
            autofocus: true,
            style: const TextStyle(color: Colors.white),
            decoration: const InputDecoration(
              border: InputBorder.none,
              contentPadding:
                  EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, null),
            child: Text('Batal',
                style: TextStyle(color: Colors.white.withOpacity(0.5))),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Simpan',
                style: TextStyle(
                    color: Color(0xFF6C63FF), fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );

    if (newName != null && newName.isNotEmpty) {
      await _storageService.renameFace(face.id, newName);
      _reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0D0D14),
      body: SafeArea(
        child: FutureBuilder<List<SavedFace>>(
          future: _facesFuture,
          builder: (context, snapshot) {
            final faces = snapshot.data ?? [];

            return CustomScrollView(
              slivers: [
                // Header
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Saved Faces',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 28,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.5,
                          ),
                        ),
                        Text(
                          '${faces.length} wajah tersimpan',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.4),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SliverToBoxAdapter(child: SizedBox(height: 24)),

                if (snapshot.connectionState == ConnectionState.waiting)
                  const SliverFillRemaining(
                    child: Center(
                      child: CircularProgressIndicator(
                          color: Color(0xFF6C63FF)),
                    ),
                  )
                else if (faces.isEmpty)
                  SliverFillRemaining(
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 80,
                            height: 80,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: const Color(0xFF6C63FF).withOpacity(0.1),
                            ),
                            child: const Icon(Icons.face_rounded,
                                color: Color(0xFF6C63FF), size: 36),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'Belum ada wajah tersimpan',
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.6),
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Analisis wajah di tab Compare,\nlalu tap "Simpan Wajah"',
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.3),
                              fontSize: 13,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    sliver: SliverGrid(
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        crossAxisSpacing: 16,
                        mainAxisSpacing: 16,
                        childAspectRatio: 0.78,
                      ),
                      delegate: SliverChildBuilderDelegate(
                        (_, i) => _FaceCard(
                          face: faces[i],
                          onDelete: () => _deleteFace(faces[i]),
                          onRename: () => _renameFace(faces[i]),
                        ),
                        childCount: faces.length,
                      ),
                    ),
                  ),

                const SliverToBoxAdapter(child: SizedBox(height: 80)),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _FaceCard extends StatelessWidget {
  final SavedFace face;
  final VoidCallback onDelete;
  final VoidCallback onRename;

  const _FaceCard({
    required this.face,
    required this.onDelete,
    required this.onRename,
  });

  @override
  Widget build(BuildContext context) {
    final file = File(face.imagePath);

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
        color: const Color(0xFF1A1A2E),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: Column(
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  file.existsSync()
                      ? Image.file(file, fit: BoxFit.cover)
                      : Container(
                          color: Colors.white.withOpacity(0.05),
                          child: Icon(Icons.person_rounded,
                              color: Colors.white.withOpacity(0.3), size: 48),
                        ),
                  // Dimensi vektor
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.6),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${face.embedding.length}d',
                        style: const TextStyle(
                          color: Color(0xFF6C63FF),
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                  ),
                  // More options
                  Positioned(
                    top: 6,
                    right: 6,
                    child: GestureDetector(
                      onTapDown: (details) {
                        showMenu(
                          context: context,
                          position: RelativeRect.fromLTRB(
                            details.globalPosition.dx,
                            details.globalPosition.dy,
                            details.globalPosition.dx,
                            details.globalPosition.dy,
                          ),
                          color: const Color(0xFF1A1A2E),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(
                                color: Colors.white.withOpacity(0.08)),
                          ),
                          items: [
                            PopupMenuItem(
                              onTap: onRename,
                              child: Row(
                                children: [
                                  const Icon(Icons.edit_rounded,
                                      size: 16, color: Color(0xFF6C63FF)),
                                  const SizedBox(width: 10),
                                  Text('Ubah Nama',
                                      style: TextStyle(
                                          color:
                                              Colors.white.withOpacity(0.8),
                                          fontSize: 13)),
                                ],
                              ),
                            ),
                            PopupMenuItem(
                              onTap: onDelete,
                              child: Row(
                                children: [
                                  const Icon(Icons.delete_rounded,
                                      size: 16, color: Color(0xFFFF5252)),
                                  const SizedBox(width: 10),
                                  Text('Hapus',
                                      style: TextStyle(
                                          color:
                                              Colors.white.withOpacity(0.8),
                                          fontSize: 13)),
                                ],
                              ),
                            ),
                          ],
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.5),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.more_vert_rounded,
                            size: 14, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    face.name,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _formatDate(face.createdAt),
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.35),
                      fontSize: 10,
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

  String _formatDate(DateTime dt) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
      'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'
    ];
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
  }
}