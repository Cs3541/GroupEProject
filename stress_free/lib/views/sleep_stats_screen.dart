import 'package:flutter/material.dart';
import '../models/sleep_session_model.dart';
import '../presenters/sleep_session_presenter.dart';
import 'package:intl/intl.dart';
import 'package:fl_chart/fl_chart.dart';

class SleepStatsScreen extends StatefulWidget {
  const SleepStatsScreen({super.key, required this.sPresenter});
  final SleepSessionPresenter sPresenter;

  @override
  State<SleepStatsScreen> createState() => _SleepStatsScreenState();

}

class _SleepStatsScreenState extends State<SleepStatsScreen> {
  final List<String> _periodFilters = ['Past Week', 'Past Month', 'Past 3 Months', 'Past 6 Months', 'Past Year', 'All Time' ];
  late String _selectedPeriod;
  bool _isLoading = true;
  List<SleepSession> _filteredSessions = [];
  int _sampleSize = 0;

   @override
  void initState() {
    super.initState();
    _selectedPeriod = _periodFilters[0];
    _initStats();

  }

  Future<void> _initStats() async {
    await widget.sPresenter.loadSessions();
    DateTime? startingDate = selectSampleStart(_selectedPeriod);
    setState(() {
      _filteredSessions = widget.sPresenter.getFilteredSessions(startingDate);
      _sampleSize = widget.sPresenter.getSampleSize(_filteredSessions);
      _isLoading = false;
    });
  } 

  DateTime? selectSampleStart(String period) {
    DateTime currentDate = DateTime.now();
    if (period == _periodFilters[0]) {
      return currentDate.subtract(Duration(days: 7));
    } else if (period == _periodFilters[1]) {
      return currentDate.subtract(Duration(days: 30));
    } else if (period == _periodFilters[2]) {
      return currentDate.subtract(Duration(days: 90));
    } else if (period == _periodFilters[3]) {
      return currentDate.subtract(Duration(days: 180));
    } else if (period == _periodFilters[4]) {
      return currentDate.subtract(Duration(days: 365));
    } else if (period == _periodFilters[5]) {
      return null; // getFilteredSessions handles  
    } else {
      return null;
    }
  }

  double getGraphInterval() {
    if (_selectedPeriod == _periodFilters[0]) {return 1;
    } else if (_selectedPeriod == _periodFilters[1]) {return 7;
    }  else if (_selectedPeriod == _periodFilters[2]) { return 14;
    }  else if (_selectedPeriod == _periodFilters[3]) {return 30; 
    } else {return 30;}
  }
  String formatTimeText(double value) {
    int totalMins = (value*60).round();
    int hours = totalMins~/60;
    int minutes = totalMins.remainder(60);
    if (minutes == 0) {
      return "${hours}h";
    } else {
      return "${hours}h${minutes}m";
    }
  }

  @override
  Widget build(BuildContext context) {
    Duration avgDuration = widget.sPresenter.getAvgSleepDuration(_filteredSessions, _sampleSize);
    DateTime? avgSleepTime = widget.sPresenter.getAvgSleepTime(_filteredSessions, _sampleSize);
    String formattedSleepAvg = avgSleepTime == null 
      ? 'N/A'
      :DateFormat('h:mm a').format(avgSleepTime);
    DateTime? avgWakeUpTime = widget.sPresenter.getAvgWakeUpTime(_filteredSessions, _sampleSize);
    String formattedWakeAvg = avgWakeUpTime == null
      ? 'N/A'
      :DateFormat('h:mm a').format(avgWakeUpTime);
    List<List<double>> graphPoints = widget.sPresenter.getGraphData(_filteredSessions);
    List<FlSpot> spots = graphPoints.map((row) {
      double x = row[0];
      double y = row[1];
      return FlSpot(x, y);
    }).toList();
    List<SleepSession> sortedSessions = widget.sPresenter.sortSessions(_filteredSessions);
    DateTime? reference = sortedSessions.isEmpty
      ? null
      : sortedSessions[0].sleepTime;
  
    return Scaffold(
      appBar: AppBar(title: Text('Sleep Statistics')),
      body: _isLoading ? Center(child: CircularProgressIndicator()):
        SingleChildScrollView(
           child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16.0),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Time Period:',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                        ), 
                        DropdownButton<String>(
                          value: _selectedPeriod,
                          items: _periodFilters.map((period) {
                            return DropdownMenuItem<String>(value: period, child: Text(period));
                          }).toList(),
                          onChanged: (String? newPeriod) {
                            if (newPeriod != null) {
                              setState(() {
                                _selectedPeriod = newPeriod;
                                DateTime? startingDate = selectSampleStart(_selectedPeriod);
                                _filteredSessions = widget.sPresenter.getFilteredSessions(startingDate);
                                _sampleSize = widget.sPresenter.getSampleSize(_filteredSessions);
                              });
                            }
                          },
                        )
                      ]
                    ),
                  )
                ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Sample Size:',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                        Text('$_sampleSize Sleep Sessions', style: TextStyle(fontSize: 30)),
                        Text('in $_selectedPeriod', style: TextStyle(fontSize: 15)),
                      ],
                    ),
                  ),
                ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Average Sleep Duration: ', 
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                        Text(formatTimeText(avgDuration.inMinutes/60), style: TextStyle(fontSize: 30))
                      ]
                    )
                  )
                ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Average Bedtime: ', 
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                        Text(formattedSleepAvg, style: TextStyle(fontSize: 30))
                      ]
                    ) 
                  )
                ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Average Wake Up Time: ', 
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                        Text(formattedWakeAvg, style: TextStyle(fontSize: 30))
                      ]
                    )
                  )
                
                ),
                Text('Sleep Duration Over Time:', 
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                SizedBox(
                  height: 300,
                  width: 400,
                  child: 
                    LineChart(
                      LineChartData(
                        lineTouchData: LineTouchData(
                          enabled: true,
                          touchTooltipData: LineTouchTooltipData(
                            getTooltipItems: (touchedSpots) {
                              return touchedSpots.map((spot) {
                                return LineTooltipItem(
                                  formatTimeText(spot.y),
                                  const TextStyle(color: Colors.white)
                                );
                              }).toList();
                            },
                          ),
                        ),
                        maxX: _filteredSessions.isNotEmpty
                          ? spots.map((s) => s.x).reduce((a, b) => a > b ? a : b) + 0.25
                          : 1,
                        minY: _filteredSessions.isNotEmpty
                          ? spots.map((s) => s.y).reduce((a, b) => a < b ? a : b) - 0.25
                          :1,
                        maxY: _filteredSessions.isNotEmpty
                          ? spots.map((s) => s.y).reduce((a, b) => a> b ? a : b) + 0.25
                          : 1,
                        titlesData: FlTitlesData(
                          topTitles: AxisTitles(
                            sideTitles: SideTitles(showTitles: false)
                          ),
                          rightTitles: AxisTitles(
                            sideTitles: SideTitles(showTitles: false)
                          ),
                          leftTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 55,
                              getTitlesWidget: (value, meta) {
                                if (value == meta.max || value == meta.min) {
                                  return const SizedBox.shrink();
                                }
                                return Text(formatTimeText(value));
                              },
                            )
                          ),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              interval: getGraphInterval(),
                              getTitlesWidget: (value, meta) {
                                if (reference == null) {
                                  return const Text('');
                                }
                                if (value == meta.max) {
                                  return const SizedBox.shrink();
                                }
                                DateTime date = reference.add(Duration(days: value.toInt()));
                                return Text(DateFormat('M/d').format(date));   
                              }
                            )
                          )
                        ),
                        lineBarsData: [
                          LineChartBarData(
                            spots: spots
                          )
                        ]
                      ) 
                    )
                )
              ]
            )
          )
        )
    );
  }
}