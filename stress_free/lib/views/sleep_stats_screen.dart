import 'package:flutter/material.dart';
import '../models/sleep_session_model.dart';
import '../presenters/sleep_session_presenter.dart';
import 'package:intl/intl.dart';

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

  @override
  Widget build(BuildContext context) {
    Duration avgDuration = widget.sPresenter.getAvgSleepDuration(_filteredSessions, _sampleSize);
    String avgDurationHours = avgDuration.inHours.toString();
    String avgDurationMinutes = avgDuration.inMinutes.remainder(60).toString();
    DateTime? avgSleepTime = widget.sPresenter.getAvgSleepTime(_filteredSessions, _sampleSize);
    String formattedSleepAvg = avgSleepTime == null 
      ? 'N/A'
      :DateFormat('h:mm a').format(avgSleepTime);
    DateTime? avgWakeUpTime = widget.sPresenter.getAvgWakeUpTime(_filteredSessions, _sampleSize);
    String formattedWakeAvg = avgWakeUpTime == null
      ? 'N/A'
      :DateFormat('h:mm a').format(avgWakeUpTime);
  
    return Scaffold(
       appBar: AppBar(title: Text('Sleep Statistics')),
       body: _isLoading ? Center(child: CircularProgressIndicator()):
        SingleChildScrollView(
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Time Period:'),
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
                ],
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Sample Size: '),
                  Text('$_sampleSize Sleep Sessions Tracked')
                  ]
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Average Sleep Duration: '),
                  Text("$avgDurationHours h  $avgDurationMinutes m")
                  ]
              ),
                Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Average Bedtime: '),
                  Text(formattedSleepAvg)
                  ]
              ),
                Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Average Wake Up Time: '),
                  Text(formattedWakeAvg)
                  ]
              ),
              Text('Sleep Duration Over Time:'),
              Text('Sleep Dueration Graph goes here')
            ]
          )
        )
    );
  }
}