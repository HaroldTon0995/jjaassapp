part of 'admin_dashboard.dart';

extension _AdminSupport on _AdminDashboardState {
  // TAB 7: AI CHAT SUPPORT (Full page chat)
  Widget _buildSupportTab(bool isDark) {
    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Container(
        decoration: BoxDecoration(
          color: AppTheme.surfaceOf(context),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
          border: Border.all(
            color: AppTheme.borderSubtle,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            // AquaBot Gradient Header
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 20.0,
                vertical: 16.0,
              ),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppTheme.navyColor, AppTheme.primaryColor],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
          color: AppTheme.surfaceOf(context),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.15),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    padding: const EdgeInsets.all(2),
                    child: ClipOval(
                      child: Image.asset(
                        'assets/images/logo_icon.jpg',
                        fit: BoxFit.cover,
                        errorBuilder: (ctx, err, stack) => const Icon(
                          Icons.water_drop_rounded,
                          color: AppTheme.primaryColor,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'AquaBot AI Management Desk',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                            color: Colors.white,
                            letterSpacing: 0.2,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            const DecoratedBox(
                              decoration: BoxDecoration(
                                color: Color(0xFF10B981),
                                shape: BoxShape.circle,
                              ),
                              child: SizedBox(width: 7, height: 7),
                            ),
                            const SizedBox(width: 6),
                            const Expanded(
                              child: Text(
                                'JJAASS Water Market • Online',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFFBAE6FD),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Reset Conversation',
                    icon: const Icon(
                      Icons.refresh_rounded,
                      color: Colors.white70,
                      size: 22,
                    ),
                    onPressed: () {
                      AiSupportService.clearHistory();
                      setState(() {
                        _supportMessages.clear();
                        _supportMessages.add({
                          'sender': 'AquaBot',
                          'message':
                              "Hello Administrator! I'm AquaBot 💧, your JJAASS Water Market management assistant.\n\nTap any topic in the Quick Inquiry Guide above, or type your question below for instant guidance on sellable products, physical containers & plastic seals, live driver GPS, borrowed gallons, or sales reports!",
                        });
                      });
                    },
                  ),
                ],
              ),
            ),

            // Collapsible Quick Inquiry FAQ Accordion
            Container(
              decoration: BoxDecoration(
                color: AppTheme.subtleBgOf(context),
                border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
              ),
              child: Theme(
                data: Theme.of(
                  context,
                ).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  initiallyExpanded: false,
                  tilePadding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 0,
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                  leading: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppTheme.primaryColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.quiz_rounded,
                      color: AppTheme.navyColor,
                      size: 20,
                    ),
                  ),
                  title: Text(
                    'Quick Inquiry Guide (FAQs)',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.headingOf(context),
                    ),
                  ),
                  subtitle: Text(
                    'Tap to browse 6 administrator & cross-role topics for instant operational answers',
                    style: TextStyle(fontSize: 11.5, color: AppTheme.mutedOf(context)),
                  ),
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 220),
                      child: Scrollbar(
                        controller: _faqScrollController,
                        thumbVisibility: true,
                        child: SingleChildScrollView(
                          controller: _faqScrollController,
                          primary: false,
                          padding: const EdgeInsets.only(right: 6),
                          physics: const BouncingScrollPhysics(),
                          child: Column(
                            children: [
                              _buildInquiryCategoryTile(
                                title: '💧 Sellable Products, Containers & Plastic Seals',
                                color: const Color(0xFF0284C7),
                                questions: [
                                  'How do I add a Sellable Water Refill product without physical stock counting?',
                                  'How do Plastic Seals (Faucet, Big Cap, Small Cap, Round Jug Cap) get consumed on Slim and Round orders?',
                                  'How do I restock physical containers & plastic seals or log Customer Borrowed Gallons?',
                                ],
                              ),
                              _buildInquiryCategoryTile(
                                title: '🚚 Live Fleet GPS & Dispatching',
                                color: const Color(0xFF10B981),
                                questions: [
                                  'How do I assign pending delivery orders to an active driver?',
                                  'How does Live Fleet GPS track the exact location and ETA of the driver?',
                                  'How do I schedule weekly collection routes for borrowed gallons?',
                                ],
                              ),
                              _buildInquiryCategoryTile(
                                title: '💰 Revenue & Sales Analytics',
                                color: const Color(0xFF0F2B5C),
                                questions: [
                                  'How do I check today total revenue from GCash vs Cash on Delivery?',
                                  'How many completed orders and pending payments do we have right now?',
                                ],
                              ),
                              _buildInquiryCategoryTile(
                                title: '👥 User Management, Roles & Security',
                                color: const Color(0xFFD97706),
                                questions: [
                                  'How do I view registered customer details and manage Driver or Customer accounts?',
                                  'How does the 3-attempt Admin login security lockout and password reset work?',
                                ],
                              ),
                              _buildInquiryCategoryTile(
                                title: '🛡️ Defect Claims, Swap Credits & Permits',
                                color: const Color(0xFF7C3AED),
                                questions: [
                                  'How do defect swap claims work from Admin approval to Customer checkout redemption?',
                                  'How do I replace station compliance permits from my laptop?',
                                  'What can Admin, Driver, and Customer roles do across the system?',
                                ],
                              ),
                              _buildInquiryCategoryTile(
                                title: '🇵🇭 Mga Tanong sa Filipino',
                                color: const Color(0xFF0D9488),
                                questions: [
                                  'Magkano po ang kabuuang kita ngayon mula sa GCash at Cash on Delivery?',
                                  'Ilan po ang natitirang Slim at Round container at mga Plastic Seal sa Physical Inventory?',
                                  'Sino-sino po ang mga customer na may hiniram na galon o nakabinbing swap claim?',
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Message List
            Expanded(
              child: ListView.builder(
                controller: _chatScrollController,
                padding: const EdgeInsets.all(18.0),
                itemCount: _supportMessages.length,
                itemBuilder: (context, index) {
                  final msg = _supportMessages[index];
                  final isBot = msg['sender'] == 'AquaBot';
                  return Align(
                    alignment: isBot
                        ? Alignment.centerLeft
                        : Alignment.centerRight,
                    child: isBot
                        ? Container(
                            margin: const EdgeInsets.only(bottom: 14),
                            padding: const EdgeInsets.all(14),
                            constraints: const BoxConstraints(maxWidth: 720),
                            decoration: BoxDecoration(
          color: AppTheme.surfaceOf(context),
                              borderRadius: const BorderRadius.only(
                                topLeft: Radius.circular(4),
                                topRight: Radius.circular(16),
                                bottomLeft: Radius.circular(16),
                                bottomRight: Radius.circular(16),
                              ),
                              border: Border.all(
                                color: const Color(0xFFBAE6FD),
                                width: 1.2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(
                                    0xFF0284C7,
                                  ).withValues(alpha: 0.06),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.smart_toy_rounded,
                                      size: 14,
                                      color: AppTheme.primaryColor,
                                    ),
                                    const SizedBox(width: 6),
                                    const Text(
                                      'AquaBot',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: AppTheme.primaryColor,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                SelectableText(
                                  msg['message'] as String,
                                  style: TextStyle(
                                    color: AppTheme.headingOf(context),
                                    fontSize: 13,
                                    height: 1.45,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : Container(
                            margin: const EdgeInsets.only(bottom: 14),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            constraints: const BoxConstraints(maxWidth: 620),
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  AppTheme.primaryColor,
                                  AppTheme.navyColor,
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.only(
                                topLeft: Radius.circular(16),
                                topRight: Radius.circular(4),
                                bottomLeft: Radius.circular(16),
                                bottomRight: Radius.circular(16),
                              ),
                            ),
                            child: Text(
                              msg['message'] as String,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                height: 1.35,
                              ),
                            ),
                          ),
                  );
                },
              ),
            ),

            // Chat Input Bar
            Container(
              padding: const EdgeInsets.all(14.0),
              decoration: BoxDecoration(
                color: AppTheme.surfaceOf(context),
                border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _supportInputController,
                      onSubmitted: _sendSupportMessage,
                      style: TextStyle(
                        fontSize: 13.5,
                        color: AppTheme.textOf(context),
                      ),
                      decoration: InputDecoration(
                        hintText:
                            'Type administration request or ask anything...',
                        hintStyle: TextStyle(
                          color: AppTheme.mutedOf(context),
                          fontSize: 13.5,
                        ),
                        filled: true,
                        fillColor: AppTheme.subtleBgOf(context),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: Color(0xFFE2E8F0),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: AppTheme.primaryColor,
                            width: 1.5,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  InkWell(
                    onTap: _isChatLoading
                        ? null
                        : () =>
                              _sendSupportMessage(_supportInputController.text),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [AppTheme.primaryColor, AppTheme.navyColor],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: AppTheme.navyColor.withValues(alpha: 0.25),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: _isChatLoading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(
                              Icons.send_rounded,
                              color: Colors.white,
                              size: 20,
                            ),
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

  Widget _buildInquiryCategoryTile({
    required String title,
    required Color color,
    required List<String> questions,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
          color: AppTheme.surfaceOf(context),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          visualDensity: VisualDensity.compact,
          tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
          childrenPadding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
          title: Text(
            title,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          children: questions.map((q) {
            return InkWell(
              onTap: () => _sendSupportMessage(q),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                margin: const EdgeInsets.symmetric(vertical: 3),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.infoBgOf(context),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: AppTheme.secondaryColor.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.help_outline_rounded,
                      size: 15,
                      color: AppTheme.primaryColor,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        q,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.headingOf(context),
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 11,
                      color: Color(0xFF94A3B8),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}