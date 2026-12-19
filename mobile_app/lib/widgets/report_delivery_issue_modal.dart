import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/helpers.dart';
import '../models/order_model.dart';
import '../providers/auth_provider.dart';
import '../services/delivery_issue_service.dart';
import '../services/image_webp_converter.dart';

class ReportDeliveryIssueModal extends StatefulWidget {
  final OrderModel order;
  final bool isBottomSheet;

  const ReportDeliveryIssueModal({
    super.key,
    required this.order,
    this.isBottomSheet = false,
  });

  static void show(BuildContext context, OrderModel order) {
    final isCollection = order.isCollectionJob ||
        order.id.toUpperCase().startsWith('#COL') ||
        order.waterType.toLowerCase().contains('collection');
    if (isCollection || order.isWalkIn) {
      Helpers.showSnackBar(
        context,
        'Issue reporting is only available for completed delivery transactions.',
        isError: true,
      );
      return;
    }

    final isNarrow = MediaQuery.of(context).size.width < 600;
    if (isNarrow) {
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (ctx) =>
            ReportDeliveryIssueModal(order: order, isBottomSheet: true),
      );
    } else {
      showDialog(
        context: context,
        barrierDismissible: true,
        builder: (ctx) =>
            ReportDeliveryIssueModal(order: order, isBottomSheet: false),
      );
    }
  }

  @override
  State<ReportDeliveryIssueModal> createState() =>
      _ReportDeliveryIssueModalState();
}

class _ReportDeliveryIssueModalState extends State<ReportDeliveryIssueModal> {
  final TextEditingController _descController = TextEditingController();
  final TextEditingController _customTypeController = TextEditingController();

  String _selectedIssueType = 'Seal Damaged';
  int _affectedCount = 1;
  String? _photoUrl;
  Uint8List? _photoBytes;
  String? _photoName;
  bool _isPickingPhoto = false;
  bool _isSubmitting = false;

  final List<String> _issueTypes = [
    'Seal Damaged',
    'Murky / Unclean Water',
    'Container Leak',
    'Broken / Missing Cap',
    'Other (Specify)',
  ];

  @override
  void initState() {
    super.initState();
    _affectedCount = 1;
  }

  @override
  void dispose() {
    _descController.dispose();
    _customTypeController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    if (_isPickingPhoto) return;
    setState(() => _isPickingPhoto = true);
    try {
      final XFile? picked = await ImagePickerPlatform.instance
          .getImageFromSource(
            source: source,
            options: const ImagePickerOptions(
              maxWidth: 800,
              maxHeight: 800,
            ),
          );
      if (picked != null) {
        final rawBytes = await picked.readAsBytes();
        final converted = await ImageWebpConverter.convertToWebp(
          bytes: rawBytes,
          originalName: picked.name,
          quality: 78,
          maxDimension: 800,
          fallbackBaseName: 'defect_evidence',
        );
        if (mounted) {
          setState(() {
            _photoBytes = converted.bytes;
            _photoName = converted.fileName;
            _photoUrl = converted.dataUrl;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        Helpers.showSnackBar(
          context,
          'Could not select photo: $e',
          isError: true,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isPickingPhoto = false);
      }
    }
  }

  Future<void> _submitReport() async {
    String finalType = _selectedIssueType;
    if (_selectedIssueType == 'Other (Specify)') {
      final custom = _customTypeController.text.trim();
      if (custom.isEmpty) {
        Helpers.showSnackBar(
          context,
          'Please specify the issue type in the field provided.',
          isError: true,
        );
        return;
      }
      finalType = custom;
    }

    if (_photoUrl == null || _photoUrl!.isEmpty) {
      Helpers.showSnackBar(
        context,
        'Please attach an actual photo of the defective gallon as evidence.',
        isError: true,
      );
      return;
    }

    final desc = _descController.text.trim();
    if (desc.isEmpty) {
      Helpers.showSnackBar(
        context,
        'Please provide a short description of the problem.',
        isError: true,
      );
      return;
    }

    setState(() => _isSubmitting = true);

    final auth = Provider.of<AuthProvider>(context, listen: false);
    final user = auth.currentUser;
    final customerId = user?.id ?? widget.order.customerId;
    final customerName = user?.name ?? widget.order.customerName;
    final customerPhone = auth.currentPhone.isNotEmpty
        ? auth.currentPhone
        : widget.order.customerPhone;

    final submitError = await DeliveryIssueService.instance.submitIssue(
      orderId: widget.order.id,
      customerId: customerId,
      customerName: customerName,
      customerPhone: customerPhone,
      issueType: finalType,
      affectedGallonsCount: _affectedCount,
      photoUrl: _photoUrl,
      photoBase64: _photoUrl,
      description: desc,
    );

    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (submitError != null) {
      Helpers.showSnackBar(
        context,
        'Could not send report to Admin: ${submitError.split('\n').first}',
        isError: true,
      );
      return;
    }
    Navigator.of(context).pop();

    Helpers.showSnackBar(
      context,
      'Issue reported for $_affectedCount gallon(s). Station Admin will review for swap replacement.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final maxGallons =
        widget.order.quantity > 0 ? widget.order.quantity : 10;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    final content = SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Issue Type Selector
          Text(
            'Issue Type',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppTheme.textOf(context),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: _issueTypes.map((type) {
              final isSel = _selectedIssueType == type;
              return ChoiceChip(
                label: Text(type),
                selected: isSel,
                showCheckmark: false,
                selectedColor: AppTheme.navyColor,
                backgroundColor: AppTheme.subtleBgOf(context),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: BorderSide(
                    color: isSel
                        ? Colors.transparent
                        : AppTheme.borderSubtleOf(context),
                  ),
                ),
                labelStyle: TextStyle(
                  color: isSel ? Colors.white : AppTheme.textOf(context),
                  fontWeight: isSel ? FontWeight.w600 : FontWeight.normal,
                  fontSize: 12,
                ),
                onSelected: (val) {
                  if (val) setState(() => _selectedIssueType = type);
                },
              );
            }).toList(),
          ),

          // Custom Issue Type Input (when "Other" is selected)
          if (_selectedIssueType == 'Other (Specify)') ...[
            const SizedBox(height: 10),
            TextField(
              controller: _customTypeController,
              autofocus: true,
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Specify issue (e.g. Broken valve, algae on handle)',
                hintStyle: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF94A3B8),
                ),
                filled: true,
                fillColor: const Color(0xFFF8FAFC),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(
                    color: AppTheme.primaryColor,
                    width: 1.5,
                  ),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
            ),
          ],

          const SizedBox(height: 16),

          // 2. Affected Quantity Stepper
          Text(
            'Defective Gallons',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppTheme.textOf(context),
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppTheme.subtleBgOf(context),
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              children: [
                IconButton(
                  onPressed: _affectedCount > 1
                      ? () => setState(() => _affectedCount--)
                      : null,
                  icon: Icon(Icons.remove, size: 18),
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 32, minHeight: 32),
                  splashRadius: 18,
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceOf(context),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    border: Border.all(color: const Color(0xFFCBD5E1)),
                  ),
                  child: Text(
                    '$_affectedCount',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textOf(context),
                    ),
                  ),
                ),
                IconButton(
                  onPressed: _affectedCount < maxGallons
                      ? () => setState(() => _affectedCount++)
                      : null,
                  icon: const Icon(Icons.add, size: 18),
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 32, minHeight: 32),
                  splashRadius: 18,
                ),
                const Spacer(),
                Text(
                  'out of $maxGallons delivered',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppTheme.mutedOf(context),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // 3. Photo Evidence (Required)
          Row(
            children: [
              Text(
                'Photo Evidence',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textOf(context),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEE2E2),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: const Text(
                  'Required',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFDC2626),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_photoBytes != null && _photoUrl != null)
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.subtleBgOf(context),
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: const Color(0xFFCBD5E1)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: SizedBox(
                      height: 150,
                      width: double.infinity,
                      child: Image.memory(
                        _photoBytes!,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        size: 16,
                        color: Color(0xFF059669),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${_photoName ?? "defect_photo.webp"} (${(_photoBytes!.lengthInBytes / 1024).toStringAsFixed(1)} KB)',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF059669),
                            fontWeight: FontWeight.w600,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: () => _pickPhoto(ImageSource.camera),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 4,
                          ),
                          child: Text(
                            'Retake',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: AppTheme.primaryColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: () => setState(() {
                          _photoUrl = null;
                          _photoBytes = null;
                          _photoName = null;
                        }),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 4,
                          ),
                          child: Text(
                            'Remove',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Color(0xFFDC2626),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            )
          else
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: _isPickingPhoto
                        ? null
                        : () => _pickPhoto(ImageSource.camera),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        color: AppTheme.subtleBgOf(context),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFCBD5E1)),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.camera_alt_rounded,
                            size: 17,
                            color: AppTheme.primaryColor,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'Take Photo',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.primaryColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: InkWell(
                    onTap: _isPickingPhoto
                        ? null
                        : () => _pickPhoto(ImageSource.gallery),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        color: AppTheme.subtleBgOf(context),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFCBD5E1)),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.photo_library_rounded,
                            size: 17,
                            color: AppTheme.primaryColor,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'From Gallery',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.primaryColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),

          const SizedBox(height: 16),

          // 4. Description Field
          Text(
            'Description',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppTheme.textOf(context),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _descController,
            maxLines: 3,
            style: const TextStyle(fontSize: 12.5),
            decoration: InputDecoration(
              hintText:
                  'Briefly explain the condition upon delivery (e.g. broken seal, leakage, murky water)...',
              hintStyle: const TextStyle(
                fontSize: 12,
                color: Color(0xFF94A3B8),
              ),
              filled: true,
              fillColor: const Color(0xFFF8FAFC),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(
                  color: AppTheme.primaryColor,
                  width: 1.5,
                ),
              ),
              contentPadding: const EdgeInsets.all(12),
            ),
          ),

          const SizedBox(height: 20),

          // 5. Submit Button (Full Width, Zero Horizontal Overflow)
          SizedBox(
            width: double.infinity,
            height: 44,
            child: ElevatedButton(
              onPressed: _isSubmitting ? null : _submitReport,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFDC2626),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                elevation: 0,
              ),
              child: _isSubmitting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : Text(
                      'Submit Claim ($_affectedCount Gallon${_affectedCount > 1 ? "s" : ""})',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );

    // Bottom Sheet on mobile
    if (widget.isBottomSheet) {
      return Container(
        decoration: BoxDecoration(
          color: AppTheme.surfaceOf(context),
          borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Drag Handle
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 8, bottom: 4),
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              // Clean Header
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 12, 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Report a Problem',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.textOf(context),
                          ),
                        ),
                        Text(
                          'Order ${widget.order.id}',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppTheme.mutedOf(context),
                          ),
                        ),
                      ],
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 20),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: AppTheme.borderSubtleOf(context)),
              Flexible(child: content),
            ],
          ),
        ),
      );
    }

    // Centered Dialog on desktop / tablet
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: Container(
        width: 500,
        constraints: const BoxConstraints(maxHeight: 620),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Report a Problem',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.textOf(context),
                        ),
                      ),
                      Text(
                        'Order ${widget.order.id}',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppTheme.mutedOf(context),
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: AppTheme.borderSubtleOf(context)),
            Flexible(child: content),
          ],
        ),
      ),
    );
  }
}