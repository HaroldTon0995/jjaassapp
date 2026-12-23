part of 'admin_dashboard.dart';

extension _AdminReports on _AdminDashboardState {
  // TAB 6: ANALYTICS & REPORTS (Realtime Income and Sales reports)
  Widget _buildReportsTab(bool isDark) {
    final orderProvider = Provider.of<OrderProvider>(context);
    final allOrders = orderProvider.orders;

    // 1. Filter orders matching report criteria (net collected revenue; excludes refunded orders & collection jobs)
    final reportOrders = allOrders.where((o) {
      if (!OrderProvider.isOrderRevenueCollected(o)) {
        return false;
      }

      final date = o.createdAt;
      switch (_reportInterval) {
        case 'Daily':
          return date.year == _selectedReportDate.year &&
              date.month == _selectedReportDate.month &&
              date.day == _selectedReportDate.day;
        case 'Weekly':
          // Start of selected date's week (assuming Sunday is start of week)
          final startOfWeek = DateTime(
            _selectedReportDate.year,
            _selectedReportDate.month,
            _selectedReportDate.day,
          ).subtract(Duration(days: _selectedReportDate.weekday % 7));
          final endOfWeek = startOfWeek.add(const Duration(days: 7));
          return date.isAfter(
                startOfWeek.subtract(const Duration(seconds: 1)),
              ) &&
              date.isBefore(endOfWeek);
        case 'Monthly':
          return date.year == _selectedReportDate.year &&
              date.month == _selectedReportDate.month;
        case 'Annually':
          return date.year == _selectedReportDate.year;
        default:
          return false;
      }
    }).toList();

    // 2. Calculations
    double totalRevenue = 0;
    int purifiedJugQty = 0;
    int setProductQty = 0;
    for (var o in reportOrders) {
      totalRevenue += o.totalAmount;
      if (o.waterType.toLowerCase().contains('complete set') ||
          o.waterType.toLowerCase().contains('set a') ||
          o.waterType.toLowerCase().contains('new container')) {
        setProductQty += o.quantity;
      } else {
        purifiedJugQty += o.quantity;
      }
    }
    double averageOrderValue = reportOrders.isEmpty
        ? 0
        : totalRevenue / reportOrders.length;
    String popularType = (purifiedJugQty >= setProductQty)
        ? 'Purified Water'
        : 'Complete Set';

    // 3. Group income for Chart Visualizer
    final List<Map<String, dynamic>> chartData = [];
    if (_reportInterval == 'Daily') {
      // Group by 6-hour slots
      final slots = [
        {
          'label': '12AM - 6AM',
          'hours': [0, 1, 2, 3, 4, 5],
          'amount': 0.0,
        },
        {
          'label': '6AM - 12PM',
          'hours': [6, 7, 8, 9, 10, 11],
          'amount': 0.0,
        },
        {
          'label': '12PM - 6PM',
          'hours': [12, 13, 14, 15, 16, 17],
          'amount': 0.0,
        },
        {
          'label': '6PM - 12AM',
          'hours': [18, 19, 20, 21, 22, 23],
          'amount': 0.0,
        },
      ];
      for (var o in reportOrders) {
        final hr = o.createdAt.hour;
        for (var slot in slots) {
          if ((slot['hours'] as List<int>).contains(hr)) {
            slot['amount'] = (slot['amount'] as double) + o.totalAmount;
          }
        }
      }
      chartData.addAll(slots);
    } else if (_reportInterval == 'Weekly') {
      // Group by Day of the Week
      final days = [
        {'label': 'Sun', 'weekday': 7, 'amount': 0.0},
        {'label': 'Mon', 'weekday': 1, 'amount': 0.0},
        {'label': 'Tue', 'weekday': 2, 'amount': 0.0},
        {'label': 'Wed', 'weekday': 3, 'amount': 0.0},
        {'label': 'Thu', 'weekday': 4, 'amount': 0.0},
        {'label': 'Fri', 'weekday': 5, 'amount': 0.0},
        {'label': 'Sat', 'weekday': 6, 'amount': 0.0},
      ];
      for (var o in reportOrders) {
        final wd = o.createdAt.weekday;
        for (var day in days) {
          if (day['weekday'] == wd) {
            day['amount'] = (day['amount'] as double) + o.totalAmount;
          }
        }
      }
      chartData.addAll(days);
    } else if (_reportInterval == 'Monthly') {
      // Group by Weeks of Month
      final weeks = [
        {
          'label': 'Week 1',
          'range': [1, 2, 3, 4, 5, 6, 7],
          'amount': 0.0,
        },
        {
          'label': 'Week 2',
          'range': [8, 9, 10, 11, 12, 13, 14],
          'amount': 0.0,
        },
        {
          'label': 'Week 3',
          'range': [15, 16, 17, 18, 19, 20, 21],
          'amount': 0.0,
        },
        {
          'label': 'Week 4',
          'range': [22, 23, 24, 25, 26, 27, 28],
          'amount': 0.0,
        },
        {
          'label': 'Week 5',
          'range': [29, 30, 31],
          'amount': 0.0,
        },
      ];
      for (var o in reportOrders) {
        final d = o.createdAt.day;
        for (var week in weeks) {
          if ((week['range'] as List<int>).contains(d)) {
            week['amount'] = (week['amount'] as double) + o.totalAmount;
          }
        }
      }
      chartData.addAll(weeks);
    } else {
      // Group by Quarter of the Year
      final quarters = [
        {
          'label': 'Q1 (Jan-Mar)',
          'months': [1, 2, 3],
          'amount': 0.0,
        },
        {
          'label': 'Q2 (Apr-Jun)',
          'months': [4, 5, 6],
          'amount': 0.0,
        },
        {
          'label': 'Q3 (Jul-Sep)',
          'months': [7, 8, 9],
          'amount': 0.0,
        },
        {
          'label': 'Q4 (Oct-Dec)',
          'months': [10, 11, 12],
          'amount': 0.0,
        },
      ];
      for (var o in reportOrders) {
        final m = o.createdAt.month;
        for (var q in quarters) {
          if ((q['months'] as List<int>).contains(m)) {
            q['amount'] = (q['amount'] as double) + o.totalAmount;
          }
        }
      }
      chartData.addAll(quarters);
    }

    // Maximum value in chart for percentage calculation
    double maxVal = 0.0;
    for (var data in chartData) {
      if ((data['amount'] as double) > maxVal) {
        maxVal = data['amount'] as double;
      }
    }
    if (maxVal == 0.0) maxVal = 100.0; // avoid divide by zero

    String reportFormattedDate = '';
    if (_reportInterval == 'Daily') {
      reportFormattedDate =
          '${_selectedReportDate.month}/${_selectedReportDate.day}/${_selectedReportDate.year}';
    } else if (_reportInterval == 'Weekly') {
      final start = _selectedReportDate.subtract(
        Duration(days: _selectedReportDate.weekday % 7),
      );
      final end = start.add(const Duration(days: 6));
      reportFormattedDate =
          'Week of ${start.month}/${start.day} to ${end.month}/${end.day}';
    } else if (_reportInterval == 'Monthly') {
      final months = [
        'Jan',
        'Feb',
        'Mar',
        'Apr',
        'May',
        'Jun',
        'Jul',
        'Aug',
        'Sep',
        'Oct',
        'Nov',
        'Dec',
      ];
      reportFormattedDate =
          '${months[_selectedReportDate.month - 1]} ${_selectedReportDate.year}';
    } else {
      reportFormattedDate = 'Year ${_selectedReportDate.year}';
    }

    final screenWidth = MediaQuery.of(context).size.width;
    final int metricCrossCount = screenWidth < 550
        ? 1
        : (screenWidth < 900 ? 2 : 4);
    final double metricAspectRatio = screenWidth < 550
        ? 3.8
        : (screenWidth < 900 ? 3.0 : 2.6);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Reports Sub-Tabs: Financial Reports vs Transaction Audit Log
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: isDark ? Colors.white10 : Colors.grey.shade100,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                for (final entry in const [
                  (0, 'Financial Reports', Icons.analytics_rounded),
                  (1, 'Transaction Audit Log', Icons.history_edu_rounded),
                ])
                  Expanded(
                    child: InkWell(
                      onTap: () => setState(() => _reportsSubTab = entry.$1),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: _reportsSubTab == entry.$1
                              ? (isDark ? AppTheme.primaryColor : Colors.white)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: _reportsSubTab == entry.$1 && !isDark
                              ? [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.06),
                                    blurRadius: 4,
                                    offset: const Offset(0, 1),
                                  ),
                                ]
                              : null,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              entry.$3,
                              size: 16,
                              color: _reportsSubTab == entry.$1
                                  ? (isDark ? Colors.white : AppTheme.navyColor)
                                  : (isDark ? Colors.white60 : Colors.black54),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              entry.$2,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: _reportsSubTab == entry.$1
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: _reportsSubTab == entry.$1
                                    ? (isDark
                                          ? Colors.white
                                          : AppTheme.navyColor)
                                    : (isDark
                                          ? Colors.white60
                                          : Colors.black54),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          if (_reportsSubTab == 1)
            TransactionAuditView(isDark: isDark)
          else ...[
            // Header with Title and Date Picker
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Financial Reports',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Viewing income generated for $reportFormattedDate',
                        style: TextStyle(
                          color: AppTheme.mutedOf(context),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    final date = await showDatePicker(
                      context: context,
                      initialDate: _selectedReportDate,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now(),
                    );
                    if (date != null) {
                      setState(() {
                        _selectedReportDate = date;
                      });
                    }
                  },
                  icon: const Icon(Icons.calendar_today_rounded, size: 14),
                  label: const Text('Change Date'),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // Interval Tab Selector
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: isDark ? Colors.white10 : Colors.grey.shade100,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: ['Daily', 'Weekly', 'Monthly', 'Annually'].map((
                  interval,
                ) {
                  final isSel = _reportInterval == interval;
                  return Expanded(
                    child: InkWell(
                      onTap: () => setState(() => _reportInterval = interval),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: isSel
                              ? AppTheme.primaryColor
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Center(
                          child: Text(
                            interval == 'Annually' ? 'Annually' : interval,
                            style: TextStyle(
                              color: isSel
                                  ? Colors.white
                                  : (isDark
                                        ? const Color(0xFF475569)
                                        : Colors.grey.shade700),
                              fontWeight: isSel
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 24),

            // Summary Metrics Cards Grid
            GridView.count(
              crossAxisCount: metricCrossCount,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 16,
              mainAxisSpacing: 16,
              childAspectRatio: metricAspectRatio,
              children: [
                _buildReportMetricCard(
                  'Total Revenue',
                  '₱${totalRevenue.toStringAsFixed(2)}',
                  Icons.payments_rounded,
                  Colors.green,
                  isDark,
                ),
                _buildReportMetricCard(
                  'Completed Orders',
                  '${reportOrders.length}',
                  Icons.check_circle_rounded,
                  Colors.blue,
                  isDark,
                ),
                _buildReportMetricCard(
                  'Average Order Value',
                  '₱${averageOrderValue.toStringAsFixed(2)}',
                  Icons.calculate_rounded,
                  Colors.orange,
                  isDark,
                ),
                _buildReportMetricCard(
                  'Popular Water',
                  popularType,
                  Icons.local_drink_rounded,
                  Colors.cyan,
                  isDark,
                ),
              ],
            ),
            const SizedBox(height: 24),

            // Visual Chart Cards
            Card(
              color: AppTheme.surfaceOf(context),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: AppTheme.borderSubtle),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Income Distribution & Breakdown',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 20),
                    ...chartData.map((data) {
                      final amount = data['amount'] as double;
                      final pct = amount / maxVal;
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8.0),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 90,
                              child: Text(
                                data['label'] as String,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: pct,
                                  minHeight: 14,
                                  backgroundColor: isDark
                                      ? Colors.white10
                                      : Colors.grey.shade100,
                                  valueColor:
                                      const AlwaysStoppedAnimation<Color>(
                                        AppTheme.primaryColor,
                                      ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              '₱${amount.toStringAsFixed(2)}',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Decision-Support Analytics (SOP #3):
            // 1. 7-Day Simple Moving-Average Demand Forecast
            _buildDemandForecastCard(allOrders, isDark),
            const SizedBox(height: 24),

            // 2. Barangay Demand Breakdown + 3. Driver Performance KPIs
            if (MediaQuery.of(context).size.width < 820) ...[
              _buildBarangayDemandCard(reportOrders, reportFormattedDate, isDark),
              const SizedBox(height: 20),
              _buildDriverKpiCard(
                allOrders,
                reportFormattedDate,
                isDark,
              ),
            ] else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _buildBarangayDemandCard(
                      reportOrders,
                      reportFormattedDate,
                      isDark,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _buildDriverKpiCard(
                      allOrders,
                      reportFormattedDate,
                      isDark,
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 24),

            // 3. Product & Jug-Type Mix (Slim vs Round) + 4. Per-Customer Analytics
            if (MediaQuery.of(context).size.width < 820) ...[
              _buildProductMixCard(reportOrders, reportFormattedDate, isDark),
              const SizedBox(height: 20),
              _buildCustomerAnalyticsCard(
                reportOrders,
                reportFormattedDate,
                isDark,
              ),
            ] else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _buildProductMixCard(
                      reportOrders,
                      reportFormattedDate,
                      isDark,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _buildCustomerAnalyticsCard(
                      reportOrders,
                      reportFormattedDate,
                      isDark,
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 24),

            // Transactions Breakdown List
            Card(
              color: AppTheme.surfaceOf(context),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: AppTheme.borderSubtle),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Contributing Orders ($reportFormattedDate)',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    reportOrders.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.symmetric(vertical: 24.0),
                            child: Center(
                              child: Text(
                                'No transactions recorded for this period.',
                              ),
                            ),
                          )
                        : SizedBox(
                            height: 420,
                            child: Scrollbar(
                              thumbVisibility: true,
                              child: Builder(
                                builder: (context) {
                                  final Map<String, List<OrderModel>>
                                  reportDivisions = {};
                                  for (var o in reportOrders) {
                                    final key = _resolveCustomerDisplayName(o);
                                    reportDivisions
                                        .putIfAbsent(key, () => [])
                                        .add(o);
                                  }

                                  return ListView(
                                    children: [
                                      for (var entry
                                          in reportDivisions.entries) ...[
                                        Container(
                                          margin: const EdgeInsets.only(
                                            top: 8,
                                            bottom: 6,
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 7,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppTheme.primaryColor
                                                .withValues(alpha: 0.08),
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                            border: Border.all(
                                              color: AppTheme.primaryColor
                                                  .withValues(alpha: 0.2),
                                            ),
                                          ),
                                          child: Row(
                                            children: [
                                              const Icon(
                                                Icons.person_pin_circle_rounded,
                                                size: 16,
                                                color: AppTheme.primaryColor,
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                'Customer Division: ${entry.key}',
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 12,
                                                  color: AppTheme.primaryColor,
                                                ),
                                              ),
                                              const Spacer(),
                                              Text(
                                                '${entry.value.length} Order${entry.value.length > 1 ? "s" : ""}',
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 11,
                                                  color: AppTheme.headingOf(
                                                    context,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        for (var o in entry.value) ...[
                                          ListTile(
                                            contentPadding:
                                                const EdgeInsets.symmetric(
                                                  horizontal: 4,
                                                  vertical: 2,
                                                ),
                                            leading: CircleAvatar(
                                              radius: 16,
                                              backgroundColor: AppTheme
                                                  .primaryColor
                                                  .withValues(alpha: 0.08),
                                              child: const Icon(
                                                Icons.receipt_long_rounded,
                                                color: AppTheme.primaryColor,
                                                size: 16,
                                              ),
                                            ),
                                            title: Text(
                                              '${o.id} • ${_resolveCustomerDisplayName(o)}',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 12,
                                              ),
                                            ),
                                            subtitle: Text(
                                              '${o.itemsSummary} • ${o.paymentMethod}\nPlaced at: ${o.createdAt.month}/${o.createdAt.day}/${o.createdAt.year} ${o.createdAt.hour % 12 == 0 ? 12 : o.createdAt.hour % 12}:${o.createdAt.minute.toString().padLeft(2, '0')} ${o.createdAt.hour >= 12 ? 'PM' : 'AM'}',
                                              style: const TextStyle(
                                                fontSize: 10,
                                              ),
                                            ),
                                            trailing: Text(
                                              o.formattedTotal,
                                              style: const TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 13,
                                                color: Colors.green,
                                              ),
                                            ),
                                          ),
                                          const Divider(height: 1),
                                        ],
                                      ],
                                    ],
                                  );
                                },
                              ),
                            ),
                          ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Export & Print Buttons
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isActionLoading
                        ? null
                        : () async {
                            setState(() => _isActionLoading = true);
                            try {
                              await orderProvider.fetchSupabaseOrders(silent: true);
                              final freshAll = orderProvider.orders;
                              final freshPeriodAll = freshAll
                                  .where((o) => _matchesSelectedReportPeriod(o.createdAt))
                                  .toList();
                              final freshReportOrders = freshPeriodAll
                                  .where(OrderProvider.isOrderRevenueCollected)
                                  .toList();
                              if (freshReportOrders.isEmpty) {
                                if (mounted) {
                                  Helpers.showSnackBar(
                                    context,
                                    'No orders available to export.',
                                    isError: true,
                                  );
                                }
                                return;
                              }
                              await ReportService.exportCSV(
                                orders: freshReportOrders,
                                interval: _reportInterval,
                                formattedDate: reportFormattedDate,
                                allOrders: freshAll,
                                periodAllOrders: freshPeriodAll,
                              );
                              if (mounted) {
                                Helpers.showSnackBar(
                                  context,
                                  'CSV report export triggered successfully!',
                                );
                              }
                            } catch (e) {
                              if (mounted) {
                                Helpers.showSnackBar(
                                  context,
                                  'Failed to export CSV: $e',
                                  isError: true,
                                );
                              }
                            } finally {
                              if (mounted) {
                                setState(() => _isActionLoading = false);
                              }
                            }
                          },
                    icon: const Icon(Icons.file_download_rounded, size: 16),
                    label: const Text(
                      'Export CSV',
                      style: TextStyle(fontSize: 11),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isActionLoading
                        ? null
                        : () async {
                            setState(() => _isActionLoading = true);
                            try {
                              await orderProvider.fetchSupabaseOrders(silent: true);
                              final freshAll = orderProvider.orders;
                              final freshPeriodAll = freshAll
                                  .where((o) => _matchesSelectedReportPeriod(o.createdAt))
                                  .toList();
                              final freshReportOrders = freshPeriodAll
                                  .where(OrderProvider.isOrderRevenueCollected)
                                  .toList();
                              if (freshReportOrders.isEmpty) {
                                if (mounted) {
                                  Helpers.showSnackBar(
                                    context,
                                    'No orders available to download.',
                                    isError: true,
                                  );
                                }
                                return;
                              }
                              await ReportService.downloadPDF(
                                orders: freshReportOrders,
                                interval: _reportInterval,
                                formattedDate: reportFormattedDate,
                                allOrders: freshAll,
                                periodAllOrders: freshPeriodAll,
                              );
                              if (mounted) {
                                Helpers.showSnackBar(
                                  context,
                                  'PDF report download triggered successfully!',
                                );
                              }
                            } catch (e) {
                              if (mounted) {
                                Helpers.showSnackBar(
                                  context,
                                  'Failed to download PDF: $e',
                                  isError: true,
                                );
                              }
                            } finally {
                              if (mounted) {
                                setState(() => _isActionLoading = false);
                              }
                            }
                          },
                    icon: const Icon(
                      Icons.download_for_offline_rounded,
                      size: 16,
                    ),
                    label: const Text(
                      'Download PDF',
                      style: TextStyle(fontSize: 11),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildReportMetricCard(
    String title,
    String value,
    IconData icon,
    Color color,
    bool isDark,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 10.0),
      decoration: BoxDecoration(
        color: AppTheme.surfaceOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderSubtle, width: 1.0),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppTheme.mutedOf(context),
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 15),
          ),
        ],
      ),
    );
  }

  /// Extracts a clean, groupable Barangay / Area label from an order address,
  /// using cached Mapbox reverse-geocoding for pinned GPS orders without text.
  String _extractReportBarangay(OrderModel o) {
    if (o.isWalkIn) return 'Walk-In / Station';
    final friendly = OrderModel.formatFriendlyAddress(o.deliveryAddress);
    final brgyMatch = RegExp(
      r'Brgy\.?\s+[A-Za-z0-9\s\-]+',
      caseSensitive: false,
    ).firstMatch(friendly);
    if (brgyMatch != null) {
      return brgyMatch.group(0)!.trim().replaceAll(RegExp(r'\s+'), ' ');
    }
    final cleaned = friendly
        .replaceFirst(RegExp(r'^Pin Delivery\s*•?\s*', caseSensitive: false), '')
        .trim();
    if (cleaned.isNotEmpty) return cleaned;

    final parsed = OrderModel.parseCoordsFromAddress(o.deliveryAddress);
    final lat = o.latitude ?? parsed?.lat;
    final lng = o.longitude ?? parsed?.lng;
    if (lat != null && lng != null) {
      final cached = ReverseGeocoderService.getCached(lat, lng);
      if (cached != null && cached.isNotEmpty) return cached;
      // Kick off background reverse-geocoding and refresh once resolved
      ReverseGeocoderService.resolvePlaceName(lat, lng).then((resolved) {
        if (resolved != null && resolved.isNotEmpty && mounted) {
          setState(() {});
        }
      });
    }
    return 'Resolving Area...';
  }

  bool _matchesSelectedReportPeriod(DateTime date) {
    switch (_reportInterval) {
      case 'Daily':
        return date.year == _selectedReportDate.year &&
            date.month == _selectedReportDate.month &&
            date.day == _selectedReportDate.day;
      case 'Weekly':
        final startOfWeek = DateTime(
          _selectedReportDate.year,
          _selectedReportDate.month,
          _selectedReportDate.day,
        ).subtract(Duration(days: _selectedReportDate.weekday % 7));
        final endOfWeek = startOfWeek.add(const Duration(days: 7));
        return date.isAfter(
              startOfWeek.subtract(const Duration(seconds: 1)),
            ) &&
            date.isBefore(endOfWeek);
      case 'Monthly':
        return date.year == _selectedReportDate.year &&
            date.month == _selectedReportDate.month;
      case 'Annually':
        return date.year == _selectedReportDate.year;
      default:
        return false;
    }
  }

  /// 7-Day Simple Moving-Average (SMA) Demand Forecasting Card.
  Widget _buildDemandForecastCard(List<OrderModel> allOrders, bool isDark) {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final last7Start = todayStart.subtract(const Duration(days: 6));
    final prev7Start = todayStart.subtract(const Duration(days: 13));

    int last7Jugs = 0;
    int prev7Jugs = 0;
    final slotCounts = <String, int>{
      '12AM–6AM': 0,
      '6AM–12PM': 0,
      '12PM–6PM': 0,
      '6PM–12AM': 0,
    };

    for (final o in allOrders) {
      if (o.isCollectionJob || o.orderStatus == OrderStatus.cancelled) continue;
      final d = o.createdAt;
      if (!d.isBefore(last7Start)) {
        last7Jugs += o.quantity;
      } else if (!d.isBefore(prev7Start) && d.isBefore(last7Start)) {
        prev7Jugs += o.quantity;
      }

      final h = d.hour;
      if (h < 6) {
        slotCounts['12AM–6AM'] = (slotCounts['12AM–6AM'] ?? 0) + o.quantity;
      } else if (h < 12) {
        slotCounts['6AM–12PM'] = (slotCounts['6AM–12PM'] ?? 0) + o.quantity;
      } else if (h < 18) {
        slotCounts['12PM–6PM'] = (slotCounts['12PM–6PM'] ?? 0) + o.quantity;
      } else {
        slotCounts['6PM–12AM'] = (slotCounts['6PM–12AM'] ?? 0) + o.quantity;
      }
    }

    final smaDaily = last7Jugs / 7.0;
    final projectedTomorrow = smaDaily > 0 ? smaDaily.ceil() : 0;
    final projectedWeekly = (smaDaily * 7).round();
    final prepTarget = projectedTomorrow > 0 ? (projectedTomorrow * 1.1).ceil() : 0;

    final double? wowPct = prev7Jugs > 0
        ? ((last7Jugs - prev7Jugs) / prev7Jugs) * 100.0
        : null;
    final infoAccent = isDark ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8);
    final String trendLabel;
    final Color trendColor;
    if (wowPct == null) {
      trendLabel = last7Jugs > 0 ? 'Baseline Week' : 'Awaiting Data';
      trendColor = infoAccent;
    } else if (wowPct >= 5.0) {
      trendLabel = '+${wowPct.toStringAsFixed(0)}% Rising';
      trendColor = AppTheme.successTextOf(context);
    } else if (wowPct <= -5.0) {
      trendLabel = '${wowPct.toStringAsFixed(0)}% Softening';
      trendColor = AppTheme.warningTextOf(context);
    } else {
      trendLabel = '${wowPct >= 0 ? "+" : ""}${wowPct.toStringAsFixed(0)}% Stable';
      trendColor = infoAccent;
    }

    String peakSlot = '6AM–12PM';
    int peakQty = -1;
    for (final entry in slotCounts.entries) {
      if (entry.value > peakQty) {
        peakQty = entry.value;
        peakSlot = entry.key;
      }
    }

    return Card(
      color: AppTheme.surfaceOf(context),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppTheme.borderSubtleOf(context)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.auto_graph_rounded,
                  size: 18,
                  color: AppTheme.primaryColor,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '7-Day Moving-Average Demand Forecast',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.headingOf(context),
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: trendColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    trendLabel,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: trendColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _buildForecastStatChip(
                  label: 'Tomorrow Forecast (SMA)',
                  value: '$projectedTomorrow jugs',
                  icon: Icons.today_rounded,
                  color: const Color(0xFF0284C7),
                ),
                _buildForecastStatChip(
                  label: 'Next 7 Days Projected',
                  value: '$projectedWeekly jugs',
                  icon: Icons.date_range_rounded,
                  color: const Color(0xFF7C3AED),
                ),
                _buildForecastStatChip(
                  label: 'Peak Order Window',
                  value: peakQty > 0 ? peakSlot : 'N/A',
                  icon: Icons.schedule_rounded,
                  color: const Color(0xFFD97706),
                ),
                _buildForecastStatChip(
                  label: 'Recommended Prep (+10%)',
                  value: '$prepTarget seals & jugs',
                  icon: Icons.inventory_2_rounded,
                  color: const Color(0xFF059669),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: AppTheme.infoBgOf(context),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: infoAccent.withValues(alpha: 0.25),
                ),
              ),
              child: Text(
                projectedTomorrow > 0
                    ? 'Decision Insight: Based on a 7-day average of ${smaDaily.toStringAsFixed(1)} jugs/day ($last7Jugs jugs this week), prepare ~$prepTarget plastic seals & filled jugs before $peakSlot.'
                    : 'Decision Insight: Place or complete orders over the next few days to unlock 7-day moving-average restock & dispatch forecasts.',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: infoAccent,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildForecastStatChip({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
  }) {
    return Container(
      constraints: const BoxConstraints(minWidth: 170),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.subtleBgOf(context),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderSubtleOf(context)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 15, color: color),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.mutedOf(context),
                ),
              ),
              Text(
                value,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.headingOf(context),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Barangay Demand Breakdown Card for dispatch & area planning.
  Widget _buildBarangayDemandCard(
    List<OrderModel> reportOrders,
    String periodLabel,
    bool isDark,
  ) {
    final Map<String, ({int orders, int jugs, double revenue})> byArea = {};
    for (final o in reportOrders) {
      final area = _extractReportBarangay(o);
      final prev = byArea[area] ?? (orders: 0, jugs: 0, revenue: 0.0);
      byArea[area] = (
        orders: prev.orders + 1,
        jugs: prev.jugs + o.quantity,
        revenue: prev.revenue + o.totalAmount,
      );
    }

    final ranked = byArea.entries.toList()
      ..sort((a, b) => b.value.jugs.compareTo(a.value.jugs));
    final top = ranked.take(6).toList();
    final maxJugs = top.isNotEmpty ? max(1, top.first.value.jugs) : 1;
    final totalAreaJugs = byArea.values.fold<int>(0, (s, e) => s + e.jugs);
    final areaInterpretation = top.isNotEmpty && totalAreaJugs > 0
        ? '${top.first.key} leads demand with ${top.first.value.jugs} of $totalAreaJugs jugs '
            '(${((top.first.value.jugs / totalAreaJugs) * 100).toStringAsFixed(0)}%). '
            'Prioritize rider dispatch and filled-jug stock for this area.'
        : null;

    return Card(
      color: AppTheme.surfaceOf(context),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppTheme.borderSubtleOf(context)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.location_city_rounded,
                  size: 18,
                  color: AppTheme.primaryColor,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Barangay Demand Breakdown ($periodLabel)',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.headingOf(context),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (top.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'No completed deliveries in this period yet.',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppTheme.mutedOf(context),
                  ),
                ),
              )
            else
              ...top.map((entry) {
                final stats = entry.value;
                final ratio = stats.jugs / maxJugs;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              entry.key,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.textOf(context),
                              ),
                            ),
                          ),
                          Text(
                            '${stats.jugs} jugs (${stats.orders}x) • ₱${stats.revenue.toStringAsFixed(0)}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.mutedOf(context),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: ratio,
                          minHeight: 8,
                          backgroundColor: isDark
                              ? Colors.white10
                              : const Color(0xFFF1F5F9),
                          valueColor: const AlwaysStoppedAnimation<Color>(
                            Color(0xFF0284C7),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            if (areaInterpretation != null) ...[
              const SizedBox(height: 10),
              _buildDataInterpretationBox(areaInterpretation, isDark),
            ],
          ],
        ),
      ),
    );
  }

  /// Driver Performance KPIs Card (deliveries, jugs, avg fulfillment time, collections).
  Widget _buildDriverKpiCard(
    List<OrderModel> allOrders,
    String periodLabel,
    bool isDark,
  ) {
    final Map<
      String,
      ({int deliveries, int collections, int jugs, double revenue, int totalMins, int timedCount})
    >
    byDriver = {};

    for (final o in allOrders) {
      if (!_matchesSelectedReportPeriod(o.createdAt)) continue;
      final dName = (o.driverName ?? '').trim();
      if (dName.isEmpty) continue;

      final isCompletedCollection =
          o.isCollectionJob && o.orderStatus == OrderStatus.completed;
      final isPaidDelivery = OrderProvider.isOrderRevenueCollected(o);
      if (!isCompletedCollection && !isPaidDelivery) continue;

      final prev = byDriver[dName] ??
          (
            deliveries: 0,
            collections: 0,
            jugs: 0,
            revenue: 0.0,
            totalMins: 0,
            timedCount: 0,
          );
      int addMins = 0;
      int addTimed = 0;
      if (o.completedAt != null && o.completedAt!.isAfter(o.createdAt)) {
        addMins = max(1, o.completedAt!.difference(o.createdAt).inMinutes);
        addTimed = 1;
      }

      byDriver[dName] = (
        deliveries: prev.deliveries + (isPaidDelivery ? 1 : 0),
        collections: prev.collections + (isCompletedCollection ? 1 : 0),
        jugs: prev.jugs + (isPaidDelivery ? o.quantity : 0),
        revenue: prev.revenue + (isPaidDelivery ? o.totalAmount : 0.0),
        totalMins: prev.totalMins + addMins,
        timedCount: prev.timedCount + addTimed,
      );
    }

    final ranked = byDriver.entries.toList()
      ..sort(
        (a, b) => (b.value.deliveries + b.value.collections)
            .compareTo(a.value.deliveries + a.value.collections),
      );
    final driverInterpretation = ranked.isNotEmpty
        ? () {
            final topD = ranked.first;
            final avg = topD.value.timedCount > 0
                ? ' with an avg fulfillment time of ${(topD.value.totalMins / topD.value.timedCount).round()} min(s)'
                : '';
            return '${topD.key} handled the most tasks (${topD.value.deliveries} deliveries, ${topD.value.jugs} jugs)$avg.';
          }()
        : null;

    return Card(
      color: AppTheme.surfaceOf(context),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppTheme.borderSubtleOf(context)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.two_wheeler_rounded,
                  size: 18,
                  color: AppTheme.primaryColor,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Driver Performance KPIs ($periodLabel)',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.headingOf(context),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (ranked.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'No rider-completed deliveries recorded in this period yet.',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppTheme.mutedOf(context),
                  ),
                ),
              )
            else
              ...ranked.map((entry) {
                final s = entry.value;
                final avgMin = s.timedCount > 0
                    ? (s.totalMins / s.timedCount).round()
                    : null;
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.subtleBgOf(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.borderSubtleOf(context)),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 16,
                        backgroundColor: AppTheme.primaryColor.withValues(alpha: 0.14),
                        child: const Icon(
                          Icons.person_rounded,
                          size: 16,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              entry.key,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.headingOf(context),
                              ),
                            ),
                            Text(
                              '${s.deliveries} deliveries (${s.jugs} jugs)'
                              '${s.collections > 0 ? " • ${s.collections} collections" : ""}'
                              '${avgMin != null ? " • Avg ${avgMin}m" : ""}',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppTheme.mutedOf(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '₱${s.revenue.toStringAsFixed(0)}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.successTextOf(context),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            if (driverInterpretation != null) ...[
              const SizedBox(height: 6),
              _buildDataInterpretationBox(driverInterpretation, isDark),
            ],
          ],
        ),
      ),
    );
  }

  /// Parses Slim and Round jug counts from an order's waterType/itemsSummary.
  ({int slim, int round}) _parseOrderJugMix(OrderModel o) {
    final text = '${o.waterType} ${o.itemsSummary}';
    final slimMatch = RegExp(r'(\d+)\s*slim', caseSensitive: false).firstMatch(text);
    final roundMatch = RegExp(r'(\d+)\s*round', caseSensitive: false).firstMatch(text);
    int slim = slimMatch != null ? int.tryParse(slimMatch.group(1)!) ?? 0 : 0;
    int round = roundMatch != null ? int.tryParse(roundMatch.group(1)!) ?? 0 : 0;
    if (slim == 0 && round == 0) {
      if (text.toLowerCase().contains('round')) {
        round = o.quantity;
      } else {
        slim = o.quantity;
      }
    }
    return (slim: slim, round: round);
  }

  /// Product & Jug-Type Mix Card (5-Gallon Slim vs Round + Refill vs Complete Set).
  Widget _buildProductMixCard(
    List<OrderModel> reportOrders,
    String periodLabel,
    bool isDark,
  ) {
    int slimJugs = 0;
    int roundJugs = 0;
    int refillJugs = 0;
    int setJugs = 0;
    int otherQty = 0;
    double refillRev = 0;
    double setRev = 0;
    double otherRev = 0;

    for (final o in reportOrders) {
      final mix = _parseOrderJugMix(o);
      slimJugs += mix.slim;
      roundJugs += mix.round;
      final lower = o.waterType.toLowerCase();
      if (lower.contains('complete set') ||
          lower.contains('set a') ||
          lower.contains('brand new') ||
          lower.contains('new container')) {
        setJugs += o.quantity;
        setRev += o.totalAmount;
      } else if (lower.contains('purified') ||
          lower.contains('alkaline') ||
          lower.contains('alkhaline') ||
          lower.contains('refill')) {
        refillJugs += o.quantity;
        refillRev += o.totalAmount;
      } else {
        otherQty += o.quantity;
        otherRev += o.totalAmount;
      }
    }

    final totalMixJugs = max(1, slimJugs + roundJugs);
    final totalProductQty = max(1, refillJugs + setJugs + otherQty);

    return Card(
      color: AppTheme.surfaceOf(context),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppTheme.borderSubtleOf(context)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.pie_chart_rounded,
                  size: 18,
                  color: AppTheme.primaryColor,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Product & Jug Type Mix ($periodLabel)',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.headingOf(context),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (reportOrders.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'No sales recorded in this period yet.',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppTheme.mutedOf(context),
                  ),
                ),
              )
            else ...[
              Text(
                'Jug Type Breakdown (Slim vs Round)',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.mutedOf(context),
                ),
              ),
              const SizedBox(height: 8),
              _buildMixBarRow(
                label: '5-Gallon Slim',
                detail:
                    '$slimJugs jugs (${((slimJugs / totalMixJugs) * 100).toStringAsFixed(0)}%)',
                ratio: slimJugs / totalMixJugs,
                color: const Color(0xFF0284C7),
                isDark: isDark,
              ),
              _buildMixBarRow(
                label: '5-Gallon Round',
                detail:
                    '$roundJugs jugs (${((roundJugs / totalMixJugs) * 100).toStringAsFixed(0)}%)',
                ratio: roundJugs / totalMixJugs,
                color: const Color(0xFF7C3AED),
                isDark: isDark,
              ),
              const SizedBox(height: 12),
              Text(
                'Product Type Breakdown',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.mutedOf(context),
                ),
              ),
              const SizedBox(height: 8),
              _buildMixBarRow(
                label: 'Water Refills',
                detail: '$refillJugs jugs • ₱${refillRev.toStringAsFixed(0)}',
                ratio: refillJugs / totalProductQty,
                color: const Color(0xFF059669),
                isDark: isDark,
              ),
              _buildMixBarRow(
                label: 'Complete Set / Brand New',
                detail: '$setJugs sets • ₱${setRev.toStringAsFixed(0)}',
                ratio: setJugs / totalProductQty,
                color: const Color(0xFFD97706),
                isDark: isDark,
              ),
              if (otherQty > 0)
                _buildMixBarRow(
                  label: 'Other Products',
                  detail: '$otherQty pcs • ₱${otherRev.toStringAsFixed(0)}',
                  ratio: otherQty / totalProductQty,
                  color: const Color(0xFF64748B),
                  isDark: isDark,
                ),
              const SizedBox(height: 10),
              _buildDataInterpretationBox(
                slimJugs >= roundJugs
                    ? '5-Gallon Slim leads volume ($slimJugs vs $roundJugs Round) — prioritize Slim seals & Brand New Slim stock.'
                    : '5-Gallon Round leads volume ($roundJugs vs $slimJugs Slim) — prioritize Round cap seals & Brand New Round stock.',
                isDark,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMixBarRow({
    required String label,
    required String detail,
    required double ratio,
    required Color color,
    required bool isDark,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textOf(context),
                  ),
                ),
              ),
              Text(
                detail,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.mutedOf(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: ratio.clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor:
                  isDark ? Colors.white10 : const Color(0xFFF1F5F9),
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
        ],
      ),
    );
  }

  /// Per-Customer Analytics Card (orders, jugs, Slim/Round mix, total spend).
  Widget _buildCustomerAnalyticsCard(
    List<OrderModel> reportOrders,
    String periodLabel,
    bool isDark,
  ) {
    final Map<
      String,
      ({int orders, int jugs, int slim, int round, double spend})
    > byCustomer = {};

    for (final o in reportOrders) {
      final name = _resolveCustomerDisplayName(o);
      final mix = _parseOrderJugMix(o);
      final prev = byCustomer[name] ??
          (orders: 0, jugs: 0, slim: 0, round: 0, spend: 0.0);
      byCustomer[name] = (
        orders: prev.orders + 1,
        jugs: prev.jugs + o.quantity,
        slim: prev.slim + mix.slim,
        round: prev.round + mix.round,
        spend: prev.spend + o.totalAmount,
      );
    }

    final ranked = byCustomer.entries.toList()
      ..sort((a, b) => b.value.spend.compareTo(a.value.spend));
    final top = ranked.take(6).toList();
    final totalSpend = byCustomer.values.fold<double>(0.0, (s, e) => s + e.spend);
    final customerInterpretation = top.isNotEmpty && totalSpend > 0
        ? '${top.first.key} is the top customer this period (₱${top.first.value.spend.toStringAsFixed(0)}, '
            '${((top.first.value.spend / totalSpend) * 100).toStringAsFixed(0)}% of revenue across ${top.first.value.orders} order${top.first.value.orders == 1 ? "" : "s"}).'
        : null;

    return Card(
      color: AppTheme.surfaceOf(context),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppTheme.borderSubtleOf(context)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.groups_rounded,
                  size: 18,
                  color: AppTheme.primaryColor,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Per-Customer Analytics ($periodLabel)',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.headingOf(context),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (top.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'No customer purchases recorded in this period yet.',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppTheme.mutedOf(context),
                  ),
                ),
              )
            else
              ...top.map((entry) {
                final c = entry.value;
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.subtleBgOf(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.borderSubtleOf(context)),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 16,
                        backgroundColor:
                            const Color(0xFF0284C7).withValues(alpha: 0.14),
                        child: const Icon(
                          Icons.person_outline_rounded,
                          size: 16,
                          color: Color(0xFF0284C7),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              entry.key,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.headingOf(context),
                              ),
                            ),
                            Text(
                              '${c.orders} order${c.orders == 1 ? "" : "s"} • ${c.jugs} jugs (${c.slim} Slim / ${c.round} Round)',
                              style: TextStyle(
                                fontSize: 11,
                                color: AppTheme.mutedOf(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '₱${c.spend.toStringAsFixed(0)}',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.successTextOf(context),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            if (customerInterpretation != null) ...[
              const SizedBox(height: 6),
              _buildDataInterpretationBox(customerInterpretation, isDark),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDataInterpretationBox(String message, bool isDark) {
    final accent = isDark ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.infoBgOf(context),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.22)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lightbulb_outline_rounded, size: 15, color: accent),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              'Interpret Data: $message',
              style: TextStyle(
                fontSize: 11.2,
                fontWeight: FontWeight.w600,
                color: accent,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
