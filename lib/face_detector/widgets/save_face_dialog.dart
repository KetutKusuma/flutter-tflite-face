import 'dart:io';
import 'package:flutter/material.dart';

/// Dialog untuk menamai dan menyimpan wajah ke penyimpanan lokal.
/// Returns nama yang diinput user, atau null jika dibatalkan.
Future<String?> showSaveFaceDialog(
  BuildContext context, {
  required File croppedFace,
}) async {
  return showDialog<String>(
    context: context,
    builder: (ctx) => _SaveFaceDialog(croppedFace: croppedFace),
  );
}

class _SaveFaceDialog extends StatefulWidget {
  final File croppedFace;
  const _SaveFaceDialog({required this.croppedFace});

  @override
  State<_SaveFaceDialog> createState() => _SaveFaceDialogState();
}

class _SaveFaceDialogState extends State<_SaveFaceDialog> {
  final _controller = TextEditingController();
  bool _isEmpty = true;

  @override
  void initState() {
    super.initState();
    _controller.addListener(() {
      setState(() => _isEmpty = _controller.text.trim().isEmpty);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: const Color(0xFF1A1A2E),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white.withOpacity(0.08)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Preview wajah
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.file(
                widget.croppedFace,
                width: 80,
                height: 80,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Simpan Wajah',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Beri nama untuk wajah ini agar mudah dikenali',
              style: TextStyle(
                color: Colors.white.withOpacity(0.45),
                fontSize: 12,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            // Text field
            Container(
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.05),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFF6C63FF).withOpacity(0.3),
                ),
              ),
              child: TextField(
                controller: _controller,
                autofocus: true,
                style: const TextStyle(color: Colors.white, fontSize: 15),
                decoration: InputDecoration(
                  hintText: 'Contoh: Budi, Pak Andi...',
                  hintStyle: TextStyle(
                    color: Colors.white.withOpacity(0.25),
                    fontSize: 14,
                  ),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  prefixIcon: Icon(
                    Icons.person_rounded,
                    color: const Color(0xFF6C63FF).withOpacity(0.7),
                    size: 20,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => Navigator.pop(context, null),
                    child: Container(
                      height: 44,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: Colors.white.withOpacity(0.05),
                        border: Border.all(
                          color: Colors.white.withOpacity(0.08),
                        ),
                      ),
                      child: Center(
                        child: Text(
                          'Batal',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.5),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: GestureDetector(
                    onTap: _isEmpty
                        ? null
                        : () =>
                            Navigator.pop(context, _controller.text.trim()),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      height: 44,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        gradient: LinearGradient(
                          colors: _isEmpty
                              ? [
                                  Colors.grey.withOpacity(0.3),
                                  Colors.grey.withOpacity(0.3),
                                ]
                              : const [
                                  Color(0xFF6C63FF),
                                  Color(0xFF9C8FFF),
                                ],
                        ),
                      ),
                      child: Center(
                        child: Text(
                          'Simpan',
                          style: TextStyle(
                            color: _isEmpty
                                ? Colors.white.withOpacity(0.3)
                                : Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}