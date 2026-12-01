import 'package:flutter/material.dart';

import '../../core/trajeto_filtro.dart';
import '../../core/trajeto_format.dart';

/// Campos de dia e faixa de horário do filtro de Trajeto.
///
/// É controlado: recebe o [filtro] e devolve o novo em [onChanged]. O seletor
/// de representante é do app (cada um tem o seu, com regras de supervisor),
/// então entra por [agentField] e aparece abaixo dos horários.
///
/// Corrige o que divergia nos apps: o "Término" abria com a hora de início, a
/// hora vinha sem zero à esquerda (`9:50` para 09:05) e o BackOffice ignorava
/// a hora já escolhida ao reabrir o relógio.
class TrajetoFilterFields extends StatelessWidget {
  const TrajetoFilterFields({
    super.key,
    required this.filtro,
    required this.onChanged,
    this.agentField,
    this.firstDate,
    this.spacing = 20,
  });

  final TrajetoFiltro filtro;
  final ValueChanged<TrajetoFiltro> onChanged;
  final Widget? agentField;

  /// Primeiro dia selecionável (padrão: 01/01/1998, como nos apps).
  final DateTime? firstDate;

  final double spacing;

  @override
  Widget build(BuildContext context) {
    final date = filtro.date;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _FieldButton(
          key: const Key('trajeto_dia'),
          icon: Icons.calendar_month,
          label: date == null ? 'Dia' : 'Dia ${TrajetoFormat.date(date)}',
          empty: date == null,
          onTap: () => _pickDate(context),
        ),
        SizedBox(height: spacing),
        Row(
          children: [
            Expanded(
              child: _FieldButton(
                key: const Key('trajeto_inicio'),
                icon: Icons.schedule,
                label: 'Início ${filtro.start ?? 'hh:mm'}',
                empty: filtro.start == null,
                onTap: () => _pickTime(context, isStart: true),
                onClear: filtro.start == null
                    ? null
                    : () => onChanged(filtro.copyWith(start: null)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _FieldButton(
                key: const Key('trajeto_termino'),
                icon: Icons.schedule,
                label: 'Término ${filtro.end ?? 'hh:mm'}',
                empty: filtro.end == null,
                onTap: () => _pickTime(context, isStart: false),
                onClear: filtro.end == null
                    ? null
                    : () => onChanged(filtro.copyWith(end: null)),
              ),
            ),
          ],
        ),
        if (agentField != null) ...[
          SizedBox(height: spacing),
          agentField!,
        ],
      ],
    );
  }

  Future<void> _pickDate(BuildContext context) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      helpText: 'Selecione o dia do trajeto',
      firstDate: firstDate ?? DateTime(1998),
      lastDate: now,
      initialDate: filtro.date ?? now,
      builder: (context, child) => Center(
        child: SizedBox(width: 400, height: 550, child: child),
      ),
    );
    if (picked != null) onChanged(filtro.copyWith(date: picked));
  }

  Future<void> _pickTime(BuildContext context, {required bool isStart}) async {
    final current = isStart ? filtro.start : filtro.end;
    final picked = await showTimePicker(
      context: context,
      helpText: 'Selecionar horário ${isStart ? 'início' : 'término'}',
      initialTime: current == null
          ? TimeOfDay.now()
          : TimeOfDay(hour: current.hour, minute: current.minute),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked == null) return;
    final value = TrajetoHora(picked.hour, picked.minute);
    onChanged(
        isStart ? filtro.copyWith(start: value) : filtro.copyWith(end: value));
  }
}

class _FieldButton extends StatelessWidget {
  const _FieldButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.empty = false,
    this.onClear,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool empty;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = empty
        ? theme.colorScheme.onSurface.withValues(alpha: 0.6)
        : theme.colorScheme.onSurface;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: theme.dividerColor)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(color: color),
              ),
            ),
            if (onClear != null)
              InkWell(
                onTap: onClear,
                child: Icon(Icons.close, size: 18, color: color),
              ),
          ],
        ),
      ),
    );
  }
}
