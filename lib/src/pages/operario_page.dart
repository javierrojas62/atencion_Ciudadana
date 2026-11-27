import 'package:flutter/material.dart';

import 'package:atencion_ciudadana/src/models/barrio_pendientes_model.dart';
import 'package:atencion_ciudadana/src/providers/auth_provider.dart';
import 'package:atencion_ciudadana/src/providers/reclamos_provider.dart';
import 'package:atencion_ciudadana/src/widgets/boton_cerrar_sesion.dart';

// Pantalla de inicio del operario.
class OperarioPage extends StatefulWidget {
  const OperarioPage({super.key});

  @override
  State<OperarioPage> createState() => _OperarioPageState();
}

class _OperarioPageState extends State<OperarioPage> {
  // ===== VARIABLES DE ESTADO =====
  late Future<List<BarrioPendientesModel>> _barrios =
      reclamosProvider.barriosConPendientes();

  // Nombres de los barrios que atiende (los asigna el admin)
  late Future<List<String>> _zonas = reclamosProvider.misZonas();

  // ===== LLAMADAS Y ACCIONES =====
  // Vuelve a pedir los datos (al deslizar hacia abajo o al volver
  // de un barrio, porque puede haber resuelto reclamos).
  // Recargo también las zonas, por si el admin se las cambió.
  Future<void> _recargar() async {
    setState(() {
      _barrios = reclamosProvider.barriosConPendientes();
      _zonas = reclamosProvider.misZonas();
    });
    await Future.wait([_barrios, _zonas]);
  }

  // ===== BUILD =====
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Reclamos pendientes'),
        actions: const [BotonCerrarSesion()],
      ),
      // Deslizando hacia abajo se actualiza la lista
      body: RefreshIndicator(onRefresh: _recargar, child: _lista()),
    );
  }

  // ===== WIDGETS =====
  Widget _lista() {
    return FutureBuilder<List<BarrioPendientesModel>>(
      future: _barrios,
      builder: (context, snapshot) {
        final List<Widget> items = [_crearEncabezado(), _crearZonas()];

        if (snapshot.hasError) {
          items.add(
            _crearMensaje(
              Icons.wifi_off,
              'No se pudieron cargar los reclamos. Deslizá hacia abajo para reintentar.',
            ),
          );
        } else if (!snapshot.hasData) {
          items.add(
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        } else if (snapshot.data!.isEmpty) {
          items.add(
            _crearMensaje(Icons.check_circle, 'No hay reclamos pendientes.'),
          );
        } else {
          items.addAll(snapshot.data!.map(_crearTarjetaBarrio));
        }

        // AlwaysScrollable para que se pueda deslizar aunque haya pocos items
        return ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 16),
          children: items,
        );
      },
    );
  }

  Widget _crearEncabezado() {
    final nombre = authProvider.perfilActual?.nombre ?? '';

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            nombre.isEmpty ? 'Hola' : 'Hola, $nombre',
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          const Text(
            'Barrios con reclamos para resolver',
            style: TextStyle(fontSize: 16, color: Colors.grey),
          ),
        ],
      ),
    );
  }

  // Card chica con los barrios que atiende. No filtro nada acá:
  // la base (RLS) ya le muestra solo los reclamos que le corresponden.
  Widget _crearZonas() {
    return FutureBuilder<List<String>>(
      future: _zonas,
      builder: (context, snapshot) {
        // Mientras carga o si falló no muestro la card: no es lo principal
        if (!snapshot.hasData) return const SizedBox.shrink();

        final zonas = snapshot.data!;
        final texto = zonas.isEmpty
            ? 'Todavía no tenés zonas asignadas: ves los reclamos sin asignar.'
            : 'Tus zonas: ${zonas.join(', ')}';

        return Card(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: ListTile(
            dense: true,
            leading: Icon(
              Icons.map,
              color: Theme.of(context).colorScheme.primary,
            ),
            title: Text(texto),
          ),
        );
      },
    );
  }

  Widget _crearMensaje(IconData icono, String texto) {
    return Padding(
      padding: const EdgeInsets.all(40),
      child: Column(
        children: [
          Icon(icono, size: 70, color: Colors.grey.shade400),
          const SizedBox(height: 12),
          Text(
            texto,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }

  Widget _crearTarjetaBarrio(BarrioPendientesModel barrio) {
    final colores = Theme.of(context).colorScheme;
    final texto = barrio.pendientes == 1
        ? '1 reclamo pendiente'
        : '${barrio.pendientes} reclamos pendientes';

    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: CircleAvatar(
          backgroundColor: colores.primaryContainer,
          child: Icon(Icons.location_city, color: colores.primary),
        ),
        title: Text(
          barrio.nombre,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(texto),
        trailing: CircleAvatar(
          radius: 14,
          backgroundColor: Colors.orange,
          child: Text(
            '${barrio.pendientes}',
            style: const TextStyle(color: Colors.white, fontSize: 13),
          ),
        ),
        onTap: () async {
          await Navigator.pushNamed(
            context,
            'operario_barrio',
            arguments: barrio,
          );
          // Al volver actualizo, por si resolvió alguno
          _recargar();
        },
      ),
    );
  }
}
