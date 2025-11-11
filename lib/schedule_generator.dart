import 'dart:isolate';
import 'dart:math';
import 'package:flutter/material.dart';
import 'models.dart';


const int MAX_DURACION_BLOQUE = 2; // Máximo 2 horas consecutivas
const int MIN_DURACION_BLOQUE = 1; // Mínimo 1 hora

/// Convierte una clase asignada a formato legible
String formatearHorario(int horaInicio, int duracion) {
  if (horaInicio < 0 || horaInicio >= 8 || horaInicio + duracion > 8) {
    return 'Horario inválido';
  }
  final inicio = HORARIOS_INICIO[horaInicio];
  final fin = HORARIOS_FIN[horaInicio + duracion - 1];
  return '$inicio - $fin';
}

// ============================================================================
// CLASES AUXILIARES
// ============================================================================

class _IsolateParams {
  final SendPort sendPort;
  final Map<String, dynamic> data;
  _IsolateParams(this.sendPort, this.data);
}

class AsignacionScore {
  final Profesor profesor;
  final int hora;
  final double score;
  AsignacionScore(this.profesor, this.hora, this.score);
}

class BloqueClases {
  final String materiaId;
  final String profesorId;
  final String grupoId;
  final int dia;
  final int horaInicio;
  final int duracion;

  BloqueClases({
    required this.materiaId,
    required this.profesorId,
    required this.grupoId,
    required this.dia,
    required this.horaInicio,
    required this.duracion,
  });

  String get horarioFormateado => formatearHorario(horaInicio, duracion);
  int get horaFin => horaInicio + duracion;
  String get horaInicioFormateada => HORARIOS_INICIO[horaInicio];
  String get horaFinFormateada => HORARIOS_FIN[horaInicio + duracion - 1];

  Map<String, dynamic> toJson() => {
    'materiaId': materiaId,
    'profesorId': profesorId,
    'grupoId': grupoId,
    'dia': dia,
    'horaInicio': horaInicio,
    'horaFin': horaFin,
    'duracion': duracion,
    'horario': horarioFormateado,
    'horarioInicio': horaInicioFormateada,
    'horarioFin': horaFinFormateada,
  };
}

class DisponibilidadProfesor {
  final String profesorId;
  final Map<int, Set<int>> _horasOcupadas;
  final List<List<bool>> disponibilidadBase;

  DisponibilidadProfesor(this.profesorId, this.disponibilidadBase)
    : _horasOcupadas = {0: <int>{}, 1: <int>{}, 2: <int>{}, 3: <int>{}, 4: <int>{}};

  bool estaDisponible(int dia, int hora) {
    if (dia < 0 || dia >= 5 || hora < 0 || hora >= 8) return false;
    if (!disponibilidadBase[dia][hora]) return false;
    return !_horasOcupadas[dia]!.contains(hora);
  }

  bool estaDisponibleBloque(int dia, int horaInicio, int duracion) {
    for (int i = 0; i < duracion; i++) {
      if (!estaDisponible(dia, horaInicio + i)) return false;
    }
    return true;
  }

  void ocuparHora(int dia, int hora) {
    if (dia >= 0 && dia < 5 && hora >= 0 && hora < 8) {
      _horasOcupadas[dia]!.add(hora);
    }
  }

  void liberarHora(int dia, int hora) {
    if (dia >= 0 && dia < 5 && hora >= 0 && hora < 8) {
      _horasOcupadas[dia]!.remove(hora);
    }
  }

  int horasLibresDia(int dia) {
    int count = 0;
    for (int h = 0; h < 8; h++) {
      if (estaDisponible(dia, h)) count++;
    }
    return count;
  }

  List<String> obtenerBloquesDia(int dia) {
    List<String> bloques = [];
    for (int h = 0; h < 8; h++) {
      if (!estaDisponible(dia, h)) {
        bloques.add(HORARIOS_INICIO[h]);
      }
    }
    return bloques;
  }
}

class SistemaDisponibilidad {
  final Map<String, DisponibilidadProfesor> _profesores;
  final Map<String, Map<int, Set<int>>> _gruposOcupados;
  final List<Grupo> grupos;

  SistemaDisponibilidad(List<Profesor> profesores, this.grupos)
    : _profesores = {},
      _gruposOcupados = {} {
    for (var prof in profesores) {
      _profesores[prof.id] = DisponibilidadProfesor(prof.id, prof.disponibilidad);
    }
    for (var grupo in grupos) {
      _gruposOcupados[grupo.id] = {0: <int>{}, 1: <int>{}, 2: <int>{}, 3: <int>{}, 4: <int>{}};
      for (int dia = 0; dia < 5; dia++) {
        final horaRecreo = grupo.turnoRecreo == 1 ? 2 : 3;
        _gruposOcupados[grupo.id]![dia]!.add(horaRecreo);
      }
    }
  }

  void asignarBloque(String grupoId, String profesorId, int dia, int horaInicio, int duracion) {
    for (int i = 0; i < duracion; i++) {
      final hora = horaInicio + i;
      if (hora < 8) {
        _gruposOcupados[grupoId]?[dia]?.add(hora);
        _profesores[profesorId]?.ocuparHora(dia, hora);
      }
    }
  }

  Map<String, dynamic> obtenerResumenProfesor(String profesorId) {
    final prof = _profesores[profesorId];
    if (prof == null) return {'profesorId': profesorId, 'dias': []};
    
    Map<String, dynamic> resumen = {'profesorId': profesorId, 'dias': []};
    for (int dia = 0; dia < 5; dia++) {
      resumen['dias'].add({
        'dia': ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes'][dia],
        'horasOcupadas': prof.obtenerBloquesDia(dia),
        'horasLibres': prof.horasLibresDia(dia),
      });
    }
    return resumen;
  }
}

/// ⭐ CONSOLIDAR EN BLOQUES - RESPETANDO MAX_DURACION_BLOQUE
List<BloqueClases> consolidarEnBloques(List<ClaseAsignada> clases) {
  final bloques = <BloqueClases>[];
  final procesadas = <ClaseAsignada>{};
  final porGrupo = <String, Map<String, Map<String, Map<int, List<ClaseAsignada>>>>>{};

  for (var clase in clases) {
    porGrupo
        .putIfAbsent(clase.grupoId, () => {})
        .putIfAbsent(clase.materiaId, () => {})
        .putIfAbsent(clase.profesorId, () => {})
        .putIfAbsent(clase.dia, () => [])
        .add(clase);
  }

  for (var grupo in porGrupo.values) {
    for (var materia in grupo.values) {
      for (var profesor in materia.values) {
        for (var clasesPorDia in profesor.values) {
          clasesPorDia.sort((a, b) => a.hora.compareTo(b.hora));
          int i = 0;
          while (i < clasesPorDia.length) {
            if (procesadas.contains(clasesPorDia[i])) {
              i++;
              continue;
            }
            final inicio = clasesPorDia[i];
            int duracion = 1;
            procesadas.add(inicio);
            
            // ⭐ LÍMITE: Solo hasta MAX_DURACION_BLOQUE horas consecutivas
            while (i + duracion < clasesPorDia.length &&
                duracion < MAX_DURACION_BLOQUE &&
                clasesPorDia[i + duracion].hora == inicio.hora + duracion &&
                !procesadas.contains(clasesPorDia[i + duracion])) {
              procesadas.add(clasesPorDia[i + duracion]);
              duracion++;
            }
            
            bloques.add(
              BloqueClases(
                materiaId: inicio.materiaId,
                profesorId: inicio.profesorId,
                grupoId: inicio.grupoId,
                dia: inicio.dia,
                horaInicio: inicio.hora,
                duracion: duracion,
              ),
            );
            i += duracion;
          }
        }
      }
    }
  }
  return bloques;
}

// ============================================================================
// PUNTO DE ENTRADA DEL ISOLATE
// ============================================================================

void _generarHorarioEnIsolate(_IsolateParams params) async {
  print('Isolate iniciado');
  try {
    final resultado = startGeneration(params.data);
    print('Enviando resultado');
    params.sendPort.send(resultado);
  } catch (e, stack) {
    print('ERROR en isolate: $e\n$stack');
    params.sendPort.send({'error': e.toString(), 'stackTrace': stack.toString()});
  }
}

// ============================================================================
// FUNCIÓN PRINCIPAL
// ============================================================================

Map<String, dynamic> startGeneration(Map<String, dynamic> data) {
  try {
    if (data.isEmpty) return {'error': 'Los datos de entrada están vacíos'};
    
    if (!data.containsKey('materias') || !data.containsKey('profesores') || !data.containsKey('grupos')) {
      return {'error': 'Faltan campos requeridos'};
    }

    if (data['materias'] is! List || data['profesores'] is! List || data['grupos'] is! List) {
      return {'error': 'Los campos deben ser listas'};
    }

    final materiasData = data['materias'] as List;
    final profesoresData = data['profesores'] as List;
    final gruposData = data['grupos'] as List;

    if (materiasData.isEmpty) return {'error': 'No hay materias'};
    if (profesoresData.isEmpty) return {'error': 'No hay profesores'};
    if (gruposData.isEmpty) return {'error': 'No hay grupos'};

    print('📊 Parseando: ${materiasData.length} materias, ${profesoresData.length} profesores, ${gruposData.length} grupos');

    final materias = <Materia>[];
    final profesores = <Profesor>[];
    final grupos = <Grupo>[];

    for (int i = 0; i < materiasData.length; i++) {
      try {
        materias.add(Materia.fromJson(materiasData[i]));
      } catch (e) {
        return {'error': 'Error en materia $i: $e'};
      }
    }

    for (int i = 0; i < profesoresData.length; i++) {
      try {
        profesores.add(Profesor.fromJson(profesoresData[i]));
      } catch (e) {
        return {'error': 'Error en profesor $i: $e'};
      }
    }

    for (int i = 0; i < gruposData.length; i++) {
      try {
        grupos.add(Grupo.fromJson(gruposData[i]));
      } catch (e) {
        return {'error': 'Error en grupo $i: $e'};
      }
    }

    print('✅ Datos parseados');

    final validacion = _validarRelacionesDatos(materias, profesores, grupos);
    if (validacion != null) return {'error': validacion};

    final generator = GeneradorVoraz(
      materias: materias,
      profesores: profesores,
      grupos: grupos,
      numDias: data['numDias'] ?? 5,
      numHoras: data['numHoras'] ?? 8,
      maxHorasPorDia: data['maxHorasPorDia'] ?? 2,
      maxHorasMuertasDefault: data['maxHorasMuertasDefault'] ?? 2,
    );

    print('🚀 Iniciando generación');
    final resultado = generator.generar();

    if (resultado.containsKey('error')) return resultado;

    final horarioRaw = resultado['horario'];
    final List<ClaseAsignada> clases;

    if (horarioRaw is List<ClaseAsignada>) {
      clases = horarioRaw;
    } else if (horarioRaw is List) {
      clases = [];
      for (var item in horarioRaw) {
        if (item is ClaseAsignada) clases.add(item);
      }
    } else {
      clases = [];
    }

    print('✅ Generadas ${clases.length} clases');

    final bloques = consolidarEnBloques(clases);
    print('📦 Consolidados ${bloques.length} bloques');

    // ⭐ VALIDAR QUE NO HAYA BLOQUES MAYORES A 2 HORAS
    for (var bloque in bloques) {
      if (bloque.duracion > MAX_DURACION_BLOQUE) {
        print('⚠️ ADVERTENCIA: Bloque de ${bloque.duracion} horas detectado');
      }
    }

    final sistema = SistemaDisponibilidad(profesores, grupos);
    for (var bloque in bloques) {
      sistema.asignarBloque(bloque.grupoId, bloque.profesorId, bloque.dia, bloque.horaInicio, bloque.duracion);
    }

    final resumenProfesores = <Map<String, dynamic>>[];
    for (var prof in profesores) {
      resumenProfesores.add(sistema.obtenerResumenProfesor(prof.id));
    }

    int totalHorasRequeridas = 0;
    for (var grupo in grupos) {
      totalHorasRequeridas += grupo.horasPorMateria.values.fold(0, (a, b) => a + b);
    }
    final cobertura = totalHorasRequeridas > 0 ? (clases.length / totalHorasRequeridas * 100) : 0.0;

    print('✅ Generación completada');

    return {
      'horario': clases.map((c) => c.toJson()).toList(),
      'bloques': bloques.map((b) => b.toJson()).toList(),
      'resumenProfesores': resumenProfesores,
      'intentos': resultado['intentos'] as int,
      'estadisticas': {
        'totalClases': clases.length,
        'totalBloques': bloques.length,
        'horasRequeridas': totalHorasRequeridas,
        'cobertura': cobertura.toStringAsFixed(1),
      },
    };
  } catch (e, stack) {
    print('💥 ERROR: $e\n$stack');
    return {'error': 'Error crítico: $e', 'stackTrace': stack.toString()};
  }
}

String? _validarRelacionesDatos(List<Materia> materias, List<Profesor> profesores, List<Grupo> grupos) {
  final materiasIds = materias.map((m) => m.id).toSet();

  for (var grupo in grupos) {
    for (var materiaId in grupo.horasPorMateria.keys) {
      if (!materiasIds.contains(materiaId)) {
        return 'Grupo ${grupo.id}: materia "$materiaId" no existe';
      }
    }
  }

  for (var profesor in profesores) {
    for (var materiaId in profesor.materiasQueImparte) {
      if (!materiasIds.contains(materiaId)) {
        return 'Profesor ${profesor.id}: materia "$materiaId" no existe';
      }
    }
    if (profesor.materiasQueImparte.isEmpty) {
      return 'Profesor ${profesor.id} sin materias';
    }
  }

  for (var materia in materias) {
    final tieneProfesor = profesores.any((p) => p.materiasQueImparte.contains(materia.id));
    if (!tieneProfesor) {
      return 'Materia "${materia.nombre}" sin profesor';
    }
  }

  return null;
}

// ============================================================================
// GENERADOR VORAZ
// ============================================================================

class GeneradorVoraz {
  final int numDias;
  final int numHoras;
  final int maxHorasPorDia;
  final int maxHorasMuertasDefault;
  final List<Materia> materias;
  final List<Profesor> profesores;
  final List<Grupo> grupos;
  final List<ClaseAsignada> horarioGenerado = [];
  late Map<String, Map<String, int>> horasRestantes;
  late SistemaDisponibilidad sistema;
  int assignmentsMade = 0;
  int totalAssignments = 0;

  GeneradorVoraz({
    required this.materias,
    required this.profesores,
    required this.grupos,
    this.numDias = 5,
    this.numHoras = 8,
    this.maxHorasPorDia = 2,
    this.maxHorasMuertasDefault = 2,
  });

  Map<String, dynamic> generar() {
    try {
      _inicializarHorasRestantes();
      _calcularTotalAsignaciones();
      sistema = SistemaDisponibilidad(profesores, grupos);

      print('📊 Total requerido: $totalAssignments');

      final validacion = _validarDisponibilidad();
      if (validacion != null) return {'error': validacion};

      // Estrategia: asignar SOLO bloques de 1-2 horas
      for (var dia = 0; dia < numDias; dia++) {
        print('📅 Día $dia ($assignmentsMade/$totalAssignments)');
        _procesarDia(dia);
      }

      // Pasadas extra
      int intentosExtra = 0;
      while (assignmentsMade < totalAssignments && intentosExtra < 5) {
        intentosExtra++;
        print('🔄 Pasada extra $intentosExtra');
        for (var dia = 0; dia < numDias; dia++) {
          _asignarTodasLasPendientesFlexible(dia);
        }
        if (assignmentsMade == totalAssignments) break;
      }

      print('✅ Completado: $assignmentsMade/$totalAssignments');

      if (assignmentsMade < totalAssignments) {
        final porcentaje = (assignmentsMade / totalAssignments * 100).toStringAsFixed(1);
        
        if (assignmentsMade / totalAssignments >= 0.70) {
          return {
            'horario': horarioGenerado,
            'intentos': assignmentsMade,
            'estadisticas': _generarEstadisticas(),
            'advertencia': 'Horario $porcentaje% completo',
          };
        }

        return {
          'error': 'Horario incompleto: $porcentaje%',
          'horario': horarioGenerado,
          'intentos': assignmentsMade,
        };
      }

      return {
        'horario': horarioGenerado,
        'intentos': assignmentsMade,
        'estadisticas': _generarEstadisticas(),
      };
    } catch (e, stack) {
      print('💥 ERROR: $e\n$stack');
      return {'error': 'Error: $e', 'horario': horarioGenerado};
    }
  }

  void _procesarDia(int dia) {
    // Primero profesores limitados
    _asignarDocentesLimitados(dia);
    
    // Luego materias por horas semanales
    for (int horas = 8; horas >= 2; horas--) {
      _asignarPorHorasSemanales(dia, horas);
    }
    
    // Finalmente pendientes
    _asignarTodasLasPendientesFlexible(dia);
  }

  void _asignarDocentesLimitados(int dia) {
    final profesoresLimitados = profesores.where((p) {
      int slots = 0;
      for (var d in p.disponibilidad) {
        for (var h in d) {
          if (h) slots++;
        }
      }
      return slots < 20;
    }).toList();

    for (var prof in profesoresLimitados) {
      for (var materiaId in prof.materiasQueImparte) {
        for (var grupo in grupos) {
          if (_necesitaAsignacion(grupo, materiaId)) {
            _intentarAsignarHoraConLimite(grupo, materiaId, dia, priorizarProfesor: prof);
          }
        }
      }
    }
  }

  void _asignarPorHorasSemanales(int dia, int horasSemanales) {
    for (var grupo in grupos) {
      final materiasConHoras = grupo.horasPorMateria.entries
          .where((e) => e.value == horasSemanales)
          .toList();

      for (var entry in materiasConHoras) {
        final materiaId = entry.key;
        if (!_necesitaAsignacion(grupo, materiaId)) continue;

        _intentarAsignarHoraConLimite(grupo, materiaId, dia);
      }
    }
  }

  void _asignarTodasLasPendientesFlexible(int dia) {
    for (var grupo in grupos) {
      for (var materiaId in grupo.horasPorMateria.keys) {
        while (_necesitaAsignacion(grupo, materiaId)) {
          if (!_intentarAsignarHoraConLimite(grupo, materiaId, dia)) {
            break;
          }
        }
      }
    }
  }

  /// ⭐ NUEVA FUNCIÓN: Asignar respetando límite de 2 horas
  bool _intentarAsignarHoraConLimite(
    Grupo grupo,
    String materiaId, 
    int dia, 
    {Profesor? priorizarProfesor}
  ) {
    final restantes = _horasRestantes(grupo.id, materiaId);
    if (restantes <= 0) return false;

    // ⭐ Intentar bloque de 2 horas SOLO si hay suficientes horas restantes
    if (restantes >= 2) {
      if (_intentarAsignarBloqueConLimite(grupo, materiaId, dia, 2, priorizarProfesor: priorizarProfesor)) {
        return true;
      }
    }

    // Intentar 1 hora
    return _intentarAsignarBloqueConLimite(grupo, materiaId, dia, 1, priorizarProfesor: priorizarProfesor);
  }

  /// ⭐ NUEVA FUNCIÓN: Asignar bloque respetando MAX_DURACION_BLOQUE
  bool _intentarAsignarBloqueConLimite(
    Grupo grupo,
    String materiaId,
    int dia,
    int duracion,
    {Profesor? priorizarProfesor}
  ) {
    // ⭐ VALIDAR: No exceder MAX_DURACION_BLOQUE
    if (duracion > MAX_DURACION_BLOQUE) {
      duracion = MAX_DURACION_BLOQUE;
    }
    if (duracion < MIN_DURACION_BLOQUE) {
      duracion = MIN_DURACION_BLOQUE;
    }

    final restantes = _horasRestantes(grupo.id, materiaId);
    if (restantes < duracion) return false;

    // Obtener profesores que imparten esta materia
    var profesoresDisponibles = profesores
        .where((p) => p.materiasQueImparte.contains(materiaId))
        .toList();

    if (priorizarProfesor != null) {
      profesoresDisponibles.remove(priorizarProfesor);
      profesoresDisponibles.insert(0, priorizarProfesor);
    }

    // Buscar horario disponible
    for (int hora = 0; hora <= numHoras - duracion; hora++) {
      // Verificar que el grupo esté disponible
      bool grupoDisponible = true;
      for (int i = 0; i < duracion; i++) {
        if (sistema._gruposOcupados[grupo.id]?[dia]?.contains(hora + i) ?? false) {
          grupoDisponible = false;
          break;
        }
      }
      if (!grupoDisponible) continue;

      // Buscar profesor disponible
      for (var profesor in profesoresDisponibles) {
        if (sistema._profesores[profesor.id]?.estaDisponibleBloque(dia, hora, duracion) ?? false) {
          // ⭐ ASIGNAR BLOQUE
          for (int i = 0; i < duracion; i++) {
            final clase = ClaseAsignada(
              materiaId: materiaId,
              profesorId: profesor.id,
              grupoId: grupo.id,
              dia: dia,
              hora: hora + i,
            );
            horarioGenerado.add(clase);
            sistema.asignarBloque(grupo.id, profesor.id, dia, hora + i, 1);
            assignmentsMade++;
          }
          _actualizarHorasRestantes(grupo.id, materiaId, cantidad: duracion);
          return true;
        }
      }
    }
    return false;
  }

  bool _necesitaAsignacion(Grupo grupo, String materiaId) {
    return _horasRestantes(grupo.id, materiaId) > 0;
  }

  int _horasRestantes(String grupoId, String materiaId) {
    return horasRestantes[grupoId]?[materiaId] ?? 0;
  }

  void _actualizarHorasRestantes(String grupoId, String materiaId, {int cantidad = 1}) {
    if (horasRestantes.containsKey(grupoId) &&
        horasRestantes[grupoId]!.containsKey(materiaId)) {
      horasRestantes[grupoId]![materiaId] = 
          (horasRestantes[grupoId]![materiaId]! - cantidad).clamp(0, 100);
    }
  }

  void _inicializarHorasRestantes() {
    horasRestantes = {};
    for (var grupo in grupos) {
      horasRestantes[grupo.id] = Map.from(grupo.horasPorMateria);
    }
  }

  void _calcularTotalAsignaciones() {
    totalAssignments = 0;
    for (var grupo in grupos) {
      for (var horas in grupo.horasPorMateria.values) {
        totalAssignments += horas;
      }
    }
  }

  String? _validarDisponibilidad() {
    for (var grupo in grupos) {
      for (var entry in grupo.horasPorMateria.entries) {
        final materiaId = entry.key;
        final horasRequeridas = entry.value;
        
        final profesoresDisponibles = profesores
            .where((p) => p.materiasQueImparte.contains(materiaId))
            .toList();
        
        if (profesoresDisponibles.isEmpty) {
          final materia = materias.firstWhere((m) => m.id == materiaId);
          return 'Grupo ${grupo.nombre}: materia "${materia.nombre}" sin profesores';
        }
      }
    }
    return null;
  }

  Map<String, dynamic> _generarEstadisticas() {
    return {
      'clasesGeneradas': horarioGenerado.length,
      'totalRequerido': totalAssignments,
      'porcentajeCompletado': (assignmentsMade / totalAssignments * 100).toStringAsFixed(1),
    };
  }
}