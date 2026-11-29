import 'package:flutter/material.dart';
import '../presenters/sleep_session_presenter.dart';

class SleepStatsScreen extends StatefulWidget {
  const SleepStatsScreen({super.key, this.sPresenter});
  final SleepSessionPresenter? sPresenter;

  @override
  State<SleepStatsScreen> createState() => _SleepStatsScreenState();

}

class _SleepStatsScreenState extends State<SleepStatsScreen> {
  final List<String> _periodFilters = ['Past Week', 'Past Month', 'Past 3 Months', 'Past 6 Months', 'Past Year', 'All Time' ];
  late String _selectedPeriod;

   @override
  void initState() {
    super.initState();
    _selectedPeriod = _periodFilters[0];

  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
       appBar: AppBar(title: Text('Sleep Statistics')),
       body: SingleChildScrollView(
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
                    setState(() {
                      _selectedPeriod = newPeriod!;
                    });
                  },
                )
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [Text('Sample Size: ')]
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [Text('Average Sleep Duration: ')]
            ),
              Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [Text('Average Bedtime: ')]
            ),
              Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [Text('Average Wake Up Time: ')]
            ),
            Text('Sleep Duration Over Time:'),
            Text('Sleep Dueration Graph goes here')
          ]
        )
       )
    );
  }
}