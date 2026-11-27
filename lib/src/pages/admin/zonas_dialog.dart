import 'package:flutter/material.dart';

import 'package:atencion_ciudadana/src/models/barrio_model.dart';
import 'package:atencion_ciudadana/src/models/usuario_model.dart';
import 'package:atencion_ciudadana/src/providers/admin_provider.dart';

// Diálogo para elegir los barrios (zonas) que atiende un operario.
class ZonasDialog extends StatefulWidget {
  final UsuarioModel operario;

  const ZonasDialog({super.key, required this.operario});

  @override
  State<ZonasDialog> createState() => _ZonasDialogState();
}

class _ZonasDialogState extends State<ZonasDialog> {
  // ===== VARIABLES DE ESTADO =====
  List<BarrioModel> _barrios = [];

  // Ids de los barrios marcados
  final Set<int> _marcados = {};

  bool _cargando = true;

  bool _guardando = false;

  String? _error;

  // ===== CICLO DE VIDA =====
  @override
  void initState() {
    super.initState();
    _cargar();
  }

  // ===== LLAMADAS Y ACCIONES =====
  // Pido las dos cosas juntas (Future.wait) para no esperar una y después la otra
  Future<void> _cargar() async {
    try {
      final resultados = await Future.wait([
        adminProvider.barrios(),
        adminProvider.zonasDeOperario(widget.operario.id),
      ]);

      final barrios = resultados[0] as List<BarrioModel>;
      final zonas = resultados[1] as List<int>;

      if (!mounted) return;
      setState(() {
        // Solo ofrezco los barrios activos
        _barrios = barrios.where((b) => b.activo).toList();
        _marcados.addAll(zonas);
        _cargando = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _cargando = false;
        _error = 'No se pudieron cargar los barrios.';
      });
    }
  }

  Future<void> _guardar() async {
    setState(() {
      _guardando = true;
      _error = null;
    });

    try {
      await adminProvider.guardarZonas(widget.operario.id, _marcados.toList());

      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on AdminException catch (e) {
      if (!mounted) return;
      setState(() {
        _guardando = false;
        _error = e.mensaje;
      });
    }
  }

  // ===== BUILD =====
  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20.0)),
      title: Text(
        'Zonas de ${widget.operario.nombre} ${widget.operario.apellido}',
      ),
      content: SizedBox(width: 420, child: _crearContenido()),
      actions: [
        TextButton(
          onPressed: _guardando ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        _crearBotonGuardar(),
      ],
    );
  }

  // ===== WIDGETS =====
  Widget _crearContenido() {
    if (_cargando) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Los reclamos nuevos de estos barrios se le asignan solo, '
            'al operario con menos pendientes.',
            style: TextStyle(color: Colors.grey),
          ),
          const SizedBox(height: 8),
          ..._barrios.map(_crearCheckBarrio),
          if (_error != null) ...[
            const SizedBox(height: 16),
            Text(_error!, style: const TextStyle(color: Colors.red)),
          ],
        ],
      ),
    );
  }

  Widget _crearCheckBarrio(BarrioModel barrio) {
    return CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(barrio.nombre),
      value: _marcados.contains(barrio.id),
      // Mientras guarda no dejo cambiar nada
      onChanged: _guardando
          ? null
          : (marcado) {
              setState(() {
                if (marcado == true) {
                  _marcados.add(barrio.id);
                } else {
                  _marcados.remove(barrio.id);
                }
              });
            },
    );
  }

  Widget _crearBotonGuardar() {
    return FilledButton(
      // Si no cargaron los barrios no hay nada que guardar
      onPressed: _guardando || _cargando || _barrios.isEmpty ? null : _guardar,
      child: _guardando
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Text('Guardar'),
    );
  }
}
