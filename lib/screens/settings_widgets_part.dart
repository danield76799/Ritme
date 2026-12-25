part of 'settings_screen.dart';

class _CustomTimePickerDialog extends StatefulWidget {
  final TimeOfDay initialTime;
  final String label;

  const _CustomTimePickerDialog({
    required this.initialTime,
    required this.label,
  });

  @override
  State<_CustomTimePickerDialog> createState() => _CustomTimePickerDialogState();
}

class _CustomTimePickerDialogState extends State<_CustomTimePickerDialog> {
  late int selectedHour;
  late int selectedMinute;

  @override
  void initState() {
    super.initState();
    selectedHour = widget.initialTime.hour;
    selectedMinute = widget.initialTime.minute;
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Container(
        width: 300,
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.label,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).textTheme.bodyMedium?.color,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Hour picker
                _buildNumberPicker(
                  value: selectedHour,
                  min: 0,
                  max: 23,
                  onChanged: (value) => setState(() => selectedHour = value),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    ':',
                    style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Theme.of(context).colorScheme.onSurface),
                  ),
                ),
                // Minute picker — stappen van 10 minuten (verzoek: geen
                // minuten-scrollen meer). Let op: tijden als 06:15 zijn dan
                // niet meer direct te kiezen; 06:10/06:20 wel.
                _buildNumberPicker(
                  value: selectedMinute,
                  min: 0,
                  max: 59,
                  step: 10,
                  onChanged: (value) => setState(() => selectedMinute = value),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(
                    AppLocalizations.of(context).annuleer,
                    style: const TextStyle(color: Colors.grey, fontSize: 16),
                  ),
                ),
                ElevatedButton(
                  onPressed: () {
                    Navigator.pop(
                      context,
                      TimeOfDay(hour: selectedHour, minute: selectedMinute),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Theme.of(context).colorScheme.primary,
                    foregroundColor: Theme.of(context).colorScheme.onPrimary,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.smallRadius)),
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  ),
                  child: Text(
                    AppLocalizations.of(context).klaar,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNumberPicker({
    required int value,
    required int min,
    required int max,
    int step = 1,
    required ValueChanged<int> onChanged,
  }) {
    return Container(
      width: 80,
      height: 180,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppTheme.smallRadius),
      ),
      child: ListWheelScrollView.useDelegate(
        itemExtent: 50,
        diameterRatio: 1.2,
        magnification: 1.2,
        useMagnifier: true,
        onSelectedItemChanged: (index) {
          onChanged(min + (index * step));
        },
        controller: FixedExtentScrollController(
          initialItem: (value - min) ~/ step,
        ),
        childDelegate: ListWheelChildBuilderDelegate(
          builder: (context, index) {
            final itemValue = min + (index * step);
            if (itemValue > max) return null;
            final isSelected = itemValue == value;
            return Container(
              alignment: Alignment.center,
              child: Text(
                itemValue.toString().padLeft(2, '0'),
                style: TextStyle(
                  fontSize: isSelected ? 28 : 20,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                  color: isSelected ? Theme.of(context).colorScheme.primary : AppTheme.mutedText(context),
                ),
              ),
            );
          },
          childCount: ((max - min) ~/ step) + 1,
        ),
      ),
    );
  }
}

