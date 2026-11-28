import 'package:flutter/material.dart';

import '../logic/app_scope.dart';
import '../logic/app_state.dart';
import '../models/models.dart';
import '../theme.dart';
import 'common.dart';

/// Buscador de clientes para Recepción al agendar: se escribe el nombre o el
/// teléfono y aparecen las coincidencias en vivo (sin una lista larga de
/// clientes). Los resultados se muestran debajo del campo y no en un overlay,
/// así funciona bien dentro de hojas inferiores con scroll.
class ClientSearchField extends StatefulWidget {
  const ClientSearchField({super.key, required this.selected, required this.onSelected});

  final Client? selected;

  /// null = se quitó la selección ("Cambiar").
  final ValueChanged<Client?> onSelected;

  @override
  State<ClientSearchField> createState() => _ClientSearchFieldState();
}

class _ClientSearchFieldState extends State<ClientSearchField> {
  final TextEditingController _q = TextEditingController();

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Widget _selectedCard(Client c) {
    return AppCard(
      color: C.primarySoft,
      borderColor: C.primary,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          UserAvatar(initials: c.initials, bytes: c.photoBytes, size: 34),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
                Text(c.phone, style: const TextStyle(fontSize: 12, color: C.inkSoft)),
              ],
            ),
          ),
          TextButton(
            onPressed: () {
              _q.clear();
              widget.onSelected(null);
            },
            child: const Text('Cambiar', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Client? sel = widget.selected;
    if (sel != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Cliente', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: C.inkSoft)),
          const SizedBox(height: 6),
          _selectedCard(sel),
        ],
      );
    }
    final AppState state = AppScope.of(context);
    final String query = _q.text;
    final List<Client> matches = state.clientsMatching(query);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppField(
          label: 'Cliente',
          controller: _q,
          hint: 'Escribe nombre o teléfono',
          prefixIcon: Icons.search,
          onChanged: (_) => setState(() {}),
        ),
        if (query.trim().isNotEmpty) ...[
          const SizedBox(height: 6),
          if (matches.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Sin coincidencias. Si es su primera visita, usa "Paciente nuevo".',
                style: TextStyle(fontSize: 12, color: C.muted),
              ),
            )
          else
            Container(
              decoration: BoxDecoration(
                border: Border.all(color: C.line),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  for (int i = 0; i < matches.length; i++) ...[
                    if (i > 0) const Divider(height: 1, color: C.line),
                    ListTile(
                      dense: true,
                      leading: UserAvatar(initials: matches[i].initials, bytes: matches[i].photoBytes, size: 30),
                      title: Text(matches[i].name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                      subtitle: Text(
                        '${matches[i].phone} · ${state.petsOfClient(matches[i].id).map((Pet p) => p.name).join(', ')}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11.5, color: C.muted),
                      ),
                      onTap: () {
                        FocusScope.of(context).unfocus();
                        widget.onSelected(matches[i]);
                      },
                    ),
                  ],
                ],
              ),
            ),
        ],
      ],
    );
  }
}
