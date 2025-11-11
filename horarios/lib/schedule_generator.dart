import 'dart:isolate';
import 'dart:math';
import 'package:flutter/material.dart';
import 'models.dart';

// ============================================================================
// CONSTANTES Y UTILIDADES
// ============================================================================
//Listas que definen el horario escolar, una define la hora en la que inicia una clase y la otra el la hora que termina la hora de clase
/* 0           → 7:00 - 7:50   (Primera hora)
    1           → 7:50 - 8:40   (Segunda hora)
    2           → 8:40 - 9:30   (Tercera hora - RECREO turno 1)
    3           → 9:30 - 10:20  (Cuarta hora - RECREO turno 2)
    4           → 10:20 - 11:10 (Quinta hora)
    5           → 11:10 - 12:00 (Sexta hora)
    6           → 12:00 - 12:50 (Séptima hora)
    7           → 12:50 - 13:40 (Octava hora)*/
//Lista inicio
const List<String> HORARIOS_INICIO = [
  '7:00',
  '7:50',
  '8:40',
  '9:30',
  '10:20',
  '11:10',
  '12:00',
  '12:50',
];
//Lista fin
const List<String> HORARIOS_FIN = [
  '7:50',
  '8:40',
  '9:30',
  '10:20',
  '11:10',
  '12:00',
  '12:50',
  '13:40',
];

/// Convierte una clase asignada a formato legible
String formatearHorario(int horaInicio, int duracion) {
  //valida los parametros recibidos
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

  Map<String, dynamic> toJson() => {
    'materiaId': materiaId,
    'profesorId': profesorId,
    'grupoId': grupoId,
    'dia': dia,
    'horaInicio': horaInicio,
    'duracion': duracion,
    'horario': horarioFormateado,
  };
}

class DisponibilidadProfesor {
  final String profesorId;
  final Map<int, Set<int>> _horasOcupadas;
  final List<List<bool>> disponibilidadBase;

  DisponibilidadProfesor(this.profesorId, this.disponibilidadBase)
    : _horasOcupadas = {
        0: <int>{},
        1: <int>{},
        2: <int>{},
        3: <int>{},
        4: <int>{},
      };

  bool estaDisponible(int dia, int hora) {
    if (dia < 0 || dia >= 5 || hora < 0 || hora >= 8) return false;
    if (!disponibilidadBase[dia][hora]) return false;
    return !_horasOcupadas[dia]!.contains(hora);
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
      _profesores[prof.id] = DisponibilidadProfesor(
        prof.id,
        prof.disponibilidad,
      );
    }
    for (var grupo in grupos) {
      _gruposOcupados[grupo.id] = {
        0: <int>{},
        1: <int>{},
        2: <int>{},
        3: <int>{},
        4: <int>{},
      };
      for (int dia = 0; dia < 5; dia++) {
        final horaRecreo = grupo.turnoRecreo == 1 ? 2 : 3;
        _gruposOcupados[grupo.id]![dia]!.add(horaRecreo);
      }
    }
  }

  void asignarBloque(
    String grupoId,
    String profesorId,
    int dia,
    int horaInicio,
    int duracion,
  ) {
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
    if (prof == null) {
      return {'profesorId': profesorId, 'dias': []};
    }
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

List<BloqueClases> consolidarEnBloques(List<ClaseAsignada> clases) {
  final bloques = <BloqueClases>[];
  final procesadas = <ClaseAsignada>{};
  final porGrupo =
      <String, Map<String, Map<String, Map<int, List<ClaseAsignada>>>>>{};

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
            while (i + duracion < clasesPorDia.length &&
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
    params.sendPort.send({
      'error': e.toString(),
      'stackTrace': stack.toString(),
    });
  }
}

// ============================================================================
// FUNCIÓN PRINCIPAL CON VALIDACIONES MEJORADAS
// ============================================================================

Map<String, dynamic> startGeneration(Map<String, dynamic> data) {
  try {
    // Validación 1: Verificar que los datos existan
    if (data.isEmpty) {
      return {'error': 'Los datos de entrada están vacíos'};
    }

    // Validación 2: Verificar estructura de datos
    if (!data.containsKey('materias') ||
        !data.containsKey('profesores') ||
        !data.containsKey('grupos')) {
      return {
        'error': 'Faltan campos requeridos: materias, profesores o grupos',
      };
    }

    // Validación 3: Verificar que sean listas
    if (data['materias'] is! List ||
        data['profesores'] is! List ||
        data['grupos'] is! List) {
      return {
        'error': 'Los campos materias, profesores y grupos deben ser listas',
      };
    }

    // Validación 4: Verificar que no estén vacías
    final materiasData = data['materias'] as List;
    final profesoresData = data['profesores'] as List;
    final gruposData = data['grupos'] as List;

    if (materiasData.isEmpty) {
      return {'error': 'No hay materias en los datos'};
    }
    if (profesoresData.isEmpty) {
      return {'error': 'No hay profesores en los datos'};
    }
    if (gruposData.isEmpty) {
      return {'error': 'No hay grupos en los datos'};
    }

    print(
      '📊 Parseando datos: ${materiasData.length} materias, ${profesoresData.length} profesores, ${gruposData.length} grupos',
    );

    // Parseo con manejo de errores individual
    final materias = <Materia>[];
    final profesores = <Profesor>[];
    final grupos = <Grupo>[];

    // Parsear materias
    for (int i = 0; i < materiasData.length; i++) {
      try {
        materias.add(Materia.fromJson(materiasData[i]));
      } catch (e) {
        print('⚠️ Error parseando materia $i: $e');
        return {'error': 'Error en materia $i: $e'};
      }
    }

    // Parsear profesores
    for (int i = 0; i < profesoresData.length; i++) {
      try {
        profesores.add(Profesor.fromJson(profesoresData[i]));
      } catch (e) {
        print('⚠️ Error parseando profesor $i: $e');
        return {'error': 'Error en profesor $i: $e'};
      }
    }

    // Parsear grupos
    for (int i = 0; i < gruposData.length; i++) {
      try {
        grupos.add(Grupo.fromJson(gruposData[i]));
      } catch (e) {
        print('⚠️ Error parseando grupo $i: $e');
        return {'error': 'Error en grupo $i: $e'};
      }
    }

    print('✅ Datos parseados correctamente');

    // Validación 5: Verificar relaciones entre datos
    final validacionRelaciones = _validarRelacionesDatos(
      materias,
      profesores,
      grupos,
    );
    if (validacionRelaciones != null) {
      return {'error': validacionRelaciones};
    }

    // Crear generador
    final generator = GeneradorVoraz(
      materias: materias,
      profesores: profesores,
      grupos: grupos,
      numDias: data['numDias'] ?? 5,
      numHoras: data['numHoras'] ?? 8,
      maxHorasPorDia: data['maxHorasPorDia'] ?? 2,
      maxHorasMuertasDefault: data['maxHorasMuertasDefault'] ?? 2,
    );

    print('🚀 Iniciando generación de horario');
    final resultado = generator.generar();

    // Si hubo error en la generación, retornar
    if (resultado.containsKey('error')) {
      return resultado;
    }

    // Extraer el horario con casting seguro
    final horarioRaw = resultado['horario'];
    final List<ClaseAsignada> clases;

    if (horarioRaw is List<ClaseAsignada>) {
      clases = horarioRaw;
    } else if (horarioRaw is List) {
      // Si es una lista de maps, necesitamos reconstruir
      clases = [];
      for (var item in horarioRaw) {
        if (item is ClaseAsignada) {
          clases.add(item);
        }
      }
    } else {
      clases = [];
    }

    print('✅ Generadas ${clases.length} clases');

    // Consolidar en bloques
    final bloques = consolidarEnBloques(clases);
    print('📦 Consolidados ${bloques.length} bloques');

    // Generar resumen de profesores
    final sistema = SistemaDisponibilidad(profesores, grupos);
    for (var bloque in bloques) {
      sistema.asignarBloque(
        bloque.grupoId,
        bloque.profesorId,
        bloque.dia,
        bloque.horaInicio,
        bloque.duracion,
      );
    }

    final resumenProfesores = <Map<String, dynamic>>[];
    for (var prof in profesores) {
      resumenProfesores.add(sistema.obtenerResumenProfesor(prof.id));
    }

    // Calcular estadísticas
    int totalHorasRequeridas = 0;
    for (var grupo in grupos) {
      totalHorasRequeridas += grupo.horasPorMateria.values.fold(
        0,
        (a, b) => a + b,
      );
    }
    final cobertura = totalHorasRequeridas > 0
        ? (clases.length / totalHorasRequeridas * 100)
        : 0.0;

    print('✅ Generación completada exitosamente');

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
    print('💥 ERROR CRÍTICO: $e\n$stack');
    return {
      'error': 'Error crítico en generación: $e',
      'stackTrace': stack.toString(),
    };
  }
}

String? _validarRelacionesDatos(
  List<Materia> materias,
  List<Profesor> profesores,
  List<Grupo> grupos,
) {
  // Crear mapas de IDs para búsqueda rápida
  final materiasIds = materias.map((m) => m.id).toSet();
  final profesoresIds = profesores.map((p) => p.id).toSet();

  // Validar que cada grupo tenga materias válidas
  for (var grupo in grupos) {
    for (var materiaId in grupo.horasPorMateria.keys) {
      if (!materiasIds.contains(materiaId)) {
        return 'Grupo ${grupo.id}: materia "$materiaId" no existe en la lista de materias';
      }
    }
  }

  // Validar que cada profesor imparta materias válidas
  for (var profesor in profesores) {
    for (var materiaId in profesor.materiasQueImparte) {
      if (!materiasIds.contains(materiaId)) {
        return 'Profesor ${profesor.id}: materia "$materiaId" no existe en la lista de materias';
      }
    }

    // Validar que el profesor imparta al menos una materia
    if (profesor.materiasQueImparte.isEmpty) {
      return 'Profesor ${profesor.id} no tiene materias asignadas';
    }
  }

  // Validar que cada materia tenga al menos un profesor que la imparta
  for (var materia in materias) {
    final tieneProfesor = profesores.any(
      (p) => p.materiasQueImparte.contains(materia.id),
    );
    if (!tieneProfesor) {
      return 'Materia "${materia.nombre}" (${materia.id}) no tiene ningún profesor asignado';
    }
  }

  // Validar disponibilidad de profesores
  for (var profesor in profesores) {
    if (profesor.disponibilidad.length != 5) {
      return 'Profesor ${profesor.id}: disponibilidad debe tener 5 días';
    }
    for (int dia = 0; dia < 5; dia++) {
      if (profesor.disponibilidad[dia].length != 8) {
        return 'Profesor ${profesor.id}: día $dia debe tener 8 horas';
      }
    }
  }

  return null;
}

// ============================================================================
// GENERADOR VORAZ
// ============================================================================

class GeneradorVoraz {
  // Configuración
  final int numDias;
  final int numHoras;
  final int maxHorasPorDia;
  final int maxHorasMuertasDefault;

  // Datos principales
  final List<Materia> materias;
  final List<Profesor> profesores;
  final List<Grupo> grupos;

  // Estado del horario
  final List<ClaseAsignada> horarioGenerado = [];
  late Map<String, Map<String, int>> horasRestantes;

  // Contadores internos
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
      // 1. Inicializar estado
      _inicializarHorasRestantes();
      _calcularTotalAsignaciones();

      print('📊 Total de asignaciones requeridas: $totalAssignments');

      // 2. Validaciones previas
      final validacion = _validarDisponibilidad();
      if (validacion != null) {
        return {'error': validacion};
      }

      // 3. Generar horario día por día con estrategia adaptativa
      for (var dia = 0; dia < numDias; dia++) {
        print(
          '📅 Procesando día $dia (${assignmentsMade}/$totalAssignments asignadas)',
        );
        _procesarDia(dia);
      }

      print('📊 Después de primera pasada: $assignmentsMade/$totalAssignments');

      // 4. PASADA EXTRA: Múltiples intentos para completar el 100%
      int intentosExtra = 0;
      while (assignmentsMade < totalAssignments && intentosExtra < 5) {
        intentosExtra++;
        print('🔄 Pasada extra $intentosExtra...');

        for (var dia = 0; dia < numDias; dia++) {
          _asignarTodasLasPendientesUltraFlexible(dia);
        }

        if (assignmentsMade == totalAssignments) {
          print('✅ ¡Completado al 100% en pasada extra $intentosExtra!');
          break;
        }
      }

      print(
        '✅ Proceso completado: $assignmentsMade/$totalAssignments asignadas',
      );

      // 5. Verificar completitud
      if (assignmentsMade < totalAssignments) {
        final porcentaje = (assignmentsMade / totalAssignments * 100)
            .toStringAsFixed(1);

        // Generar reporte de materias no asignadas
        final noAsignadas = <String>[];
        for (var grupo in grupos) {
          for (var materiaId in grupo.horasPorMateria.keys) {
            final restantes = _horasRestantes(grupo.id, materiaId);
            if (restantes > 0) {
              final materia = materias.firstWhere((m) => m.id == materiaId);
              noAsignadas.add(
                '${grupo.nombre} - ${materia.nombre}: $restantes hrs',
              );
            }
          }
        }

        print('⚠️ Materias sin completar:');
        for (var item in noAsignadas.take(10)) {
          print('  - $item');
        }
        if (noAsignadas.length > 10) {
          print('  ... y ${noAsignadas.length - 10} más');
        }

        // Si se completó más del 70%, considerarlo aceptable
        if (assignmentsMade / totalAssignments >= 0.70) {
          print('✅ Horario aceptable: $porcentaje% completado');
          return {
            'horario': horarioGenerado, // Devolver objetos directamente
            'intentos': assignmentsMade,
            'estadisticas': _generarEstadisticas(),
            'advertencia':
                'Horario incompleto pero aceptable: $assignmentsMade/$totalAssignments ($porcentaje%)',
            'materiasNoAsignadas': noAsignadas,
          };
        }

        return {
          'error':
              'Horario incompleto: $assignmentsMade/$totalAssignments asignadas ($porcentaje%)',
          'horario': horarioGenerado, // Devolver objetos directamente
          'intentos': assignmentsMade,
          'materiasNoAsignadas': noAsignadas,
        };
      }

      return {
        'horario':
            horarioGenerado, // Devolver objetos ClaseAsignada directamente
        'intentos': assignmentsMade,
        'estadisticas': _generarEstadisticas(),
      };
    } catch (e, stack) {
      print('💥 ERROR en generar(): $e\n$stack');
      return {
        'error': 'Error en generación: $e',
        'horario': horarioGenerado, // Devolver objetos directamente
      };
    }
  }

  void _procesarDia(int dia) {
    switch (dia) {
      case 0: // Lunes - Establecer base sólida
        _estrategiaLunes(dia);
        break;
      case 1: // Martes - Materias grandes y medianas
        _estrategiaMartes(dia);
        break;
      case 2: // Miércoles - Equilibrar y ajustar
        _estrategiaMiercoles(dia);
        break;
      case 3: // Jueves - Materias pequeñas y pendientes
        _estrategiaJueves(dia);
        break;
      case 4: // Viernes - Completar todas las asignaciones
        _estrategiaViernes(dia);
        break;
      default: // Días adicionales - Completar inteligentemente
        _estrategiaGeneral(dia);
    }
  }

  void _estrategiaLunes(int dia) {
    print('  🎯 Lunes: Priorizar materias críticas y bloques');

    _asignarDocentesLimitados(dia);
    _asignarPorHorasSemanales(dia, 6, intentarBloque: true);
    _asignarPorHorasSemanales(dia, 5, intentarBloque: false);
    _asignarPorHorasSemanales(dia, 4, intentarBloque: false);
    _asignarTodasLasPendientes(dia);
  }

  void _estrategiaMartes(int dia) {
    print('  🎯 Martes: Continuar con todas las materias');

    _asignarDocentesLimitados(dia);
    _asignarPorHorasSemanales(dia, 6, intentarBloque: true);
    _asignarPorHorasSemanales(dia, 5, intentarBloque: false);
    _asignarPorHorasSemanales(dia, 4, intentarBloque: false);
    _asignarPorHorasSemanales(dia, 3, intentarBloque: false);
    _asignarPorHorasSemanales(dia, 2, intentarBloque: false);
    _asignarMateriasSinHoras(dia);
    _asignarTodasLasPendientes(dia);
  }

  void _estrategiaMiercoles(int dia) {
    print('  🎯 Miércoles: Equilibrar todas las materias');

    _asignarDocentesLimitados(dia);
    for (int horas = 6; horas >= 2; horas--) {
      _asignarPorHorasSemanales(dia, horas, intentarBloque: horas >= 5);
    }
    _asignarTodasLasPendientes(dia);
  }

  void _estrategiaJueves(int dia) {
    print('  🎯 Jueves: Completar materias pendientes');

    _asignarDocentesLimitados(dia);
    for (int horas = 6; horas >= 2; horas--) {
      _asignarPorHorasSemanales(dia, horas, intentarBloque: false);
    }
    _asignarTodasLasPendientes(dia);
  }

  void _estrategiaViernes(int dia) {
    print(
      '  🎯 Viernes: Completar TODAS las asignaciones con máxima flexibilidad',
    );

    _asignarDocentesLimitados(dia);
    _asignarTodasLasPendientesFlexible(dia);
  }

  void _estrategiaGeneral(int dia) {
    print('  🎯 Día $dia: Estrategia general con máxima flexibilidad');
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
            if (_intentarAsignarHora(
              grupo,
              materiaId,
              dia,
              priorizarProfesor: prof,
            )) {
              _actualizarHorasRestantes(grupo.id, materiaId);
            }
          }
        }
      }
    }
  }

  void _asignarPorHorasSemanales(
    int dia,
    int horasSemanales, {
    required bool intentarBloque,
  }) {
    for (var grupo in grupos) {
      final materiasConHoras = grupo.horasPorMateria.entries
          .where((e) => e.value == horasSemanales)
          .toList();

      for (var entry in materiasConHoras) {
        final materiaId = entry.key;

        if (!_necesitaAsignacion(grupo, materiaId)) continue;

        if (intentarBloque && _horasRestantes(grupo.id, materiaId) >= 2) {
          if (_intentarAsignarBloque(grupo, materiaId, dia)) {
            _actualizarHorasRestantes(grupo.id, materiaId, cantidad: 2);
            continue;
          }
        }

        if (_intentarAsignarHora(grupo, materiaId, dia)) {
          _actualizarHorasRestantes(grupo.id, materiaId);
        }
      }
    }
  }

  void _asignarMateriasSinHoras(int dia) {
    for (var grupo in grupos) {
      for (var materiaId in grupo.horasPorMateria.keys) {
        final yaAsignada = horarioGenerado.any(
          (c) => c.grupoId == grupo.id && c.materiaId == materiaId,
        );

        if (!yaAsignada && _necesitaAsignacion(grupo, materiaId)) {
          if (_intentarAsignarHora(grupo, materiaId, dia)) {
            _actualizarHorasRestantes(grupo.id, materiaId);
          }
        }
      }
    }
  }

  void _asignarTodasLasPendientes(int dia) {
    bool asignoAlgo = true;
    int iteraciones = 0;

    while (asignoAlgo && iteraciones < 100) {
      asignoAlgo = false;
      iteraciones++;

      for (var grupo in grupos) {
        for (var materiaId in grupo.horasPorMateria.keys) {
          if (_necesitaAsignacion(grupo, materiaId)) {
            if (_intentarAsignarHora(grupo, materiaId, dia)) {
              _actualizarHorasRestantes(grupo.id, materiaId);
              asignoAlgo = true;
            }
          }
        }
      }
    }
  }

  void _asignarTodasLasPendientesFlexible(int dia) {
    bool asignoAlgo = true;
    int iteraciones = 0;

    // Primera pasada: intento normal
    while (asignoAlgo && iteraciones < 50) {
      asignoAlgo = false;
      iteraciones++;

      for (var grupo in grupos) {
        for (var materiaId in grupo.horasPorMateria.keys) {
          if (_necesitaAsignacion(grupo, materiaId)) {
            if (_intentarAsignarHora(grupo, materiaId, dia)) {
              _actualizarHorasRestantes(grupo.id, materiaId);
              asignoAlgo = true;
            }
          }
        }
      }
    }

    // Segunda pasada: modo flexible (ignorar límite de horas por día)
    print('  🔄 Activando modo flexible...');
    asignoAlgo = true;
    iteraciones = 0;

    while (asignoAlgo && iteraciones < 100) {
      asignoAlgo = false;
      iteraciones++;

      for (var grupo in grupos) {
        for (var materiaId in grupo.horasPorMateria.keys) {
          if (_necesitaAsignacion(grupo, materiaId)) {
            if (_intentarAsignarHoraFlexible(grupo, materiaId, dia)) {
              _actualizarHorasRestantes(grupo.id, materiaId);
              asignoAlgo = true;
            }
          }
        }
      }
    }
  }

  void _asignarTodasLasPendientesUltraFlexible(int dia) {
    // Modo ULTRA flexible: intenta asignar sin restricciones de horas muertas
    bool asignoAlgo = true;
    int iteraciones = 0;

    while (asignoAlgo && iteraciones < 200) {
      asignoAlgo = false;
      iteraciones++;

      for (var grupo in grupos) {
        for (var materiaId in grupo.horasPorMateria.keys) {
          if (_necesitaAsignacion(grupo, materiaId)) {
            final candidatos = _evaluarCandidatosUltraFlexible(
              grupo,
              materiaId,
              dia,
            );

            for (var candidato in candidatos) {
              if (_asignarClase(
                grupo,
                materiaId,
                candidato.profesor,
                dia,
                candidato.hora,
                1,
              )) {
                _actualizarHorasRestantes(grupo.id, materiaId);
                asignoAlgo = true;
                break;
              }
            }
          }
        }
      }
    }
  }

  List<AsignacionScore> _evaluarCandidatosUltraFlexible(
    Grupo grupo,
    String materiaId,
    int dia,
  ) {
    // Evaluación sin restricción de horas muertas
    final candidatos = <AsignacionScore>[];
    final profesoresCandidatos = profesores
        .where((p) => p.materiasQueImparte.contains(materiaId))
        .toList();

    for (var prof in profesoresCandidatos) {
      for (var hora = 0; hora < numHoras; hora++) {
        if (hora == grupo.turnoRecreo) continue;
        if (!prof.disponibilidad[dia][hora]) continue;
        if (_tieneConflicto(grupo.id, prof.id, dia, hora)) continue;

        // NO verificar horas muertas en modo ultra flexible

        double score = 0;
        score += (numHoras - hora) * 10;

        final cargaActual = horarioGenerado
            .where((c) => c.profesorId == prof.id)
            .length;
        score -= cargaActual * 2;

        candidatos.add(AsignacionScore(prof, hora, score));
      }
    }

    candidatos.sort((a, b) => b.score.compareTo(a.score));
    return candidatos;
  }

  bool _intentarAsignarHoraFlexible(
    Grupo grupo,
    String materiaId,
    int dia, {
    Profesor? priorizarProfesor,
  }) {
    // Versión flexible que ignora el límite de maxHorasPorDia
    final candidatos = _evaluarCandidatos(
      grupo,
      materiaId,
      dia,
      priorizarProfesor,
    );

    for (var candidato in candidatos) {
      if (_asignarClase(
        grupo,
        materiaId,
        candidato.profesor,
        dia,
        candidato.hora,
        1,
      )) {
        return true;
      }
    }

    return false;
  }

  bool _intentarAsignarHora(
    Grupo grupo,
    String materiaId,
    int dia, {
    Profesor? priorizarProfesor,
  }) {
    final horasYaAsignadasHoy = _contarHorasHoy(grupo.id, materiaId, dia);
    if (horasYaAsignadasHoy >= maxHorasPorDia) return false;

    final candidatos = _evaluarCandidatos(
      grupo,
      materiaId,
      dia,
      priorizarProfesor,
    );

    for (var candidato in candidatos) {
      if (_asignarClase(
        grupo,
        materiaId,
        candidato.profesor,
        dia,
        candidato.hora,
        1,
      )) {
        return true;
      }
    }

    return false;
  }

  bool _intentarAsignarBloque(Grupo grupo, String materiaId, int dia) {
    final horasYaAsignadasHoy = _contarHorasHoy(grupo.id, materiaId, dia);
    if (horasYaAsignadasHoy + 2 > maxHorasPorDia) return false;

    final profesoresCandidatos = profesores
        .where((p) => p.materiasQueImparte.contains(materiaId))
        .toList();

    for (var prof in profesoresCandidatos) {
      for (var hora = 0; hora < numHoras - 1; hora++) {
        if (hora == grupo.turnoRecreo || hora + 1 == grupo.turnoRecreo)
          continue;
        if (!prof.disponibilidad[dia][hora] ||
            !prof.disponibilidad[dia][hora + 1])
          continue;
        if (_tieneConflicto(grupo.id, prof.id, dia, hora) ||
            _tieneConflicto(grupo.id, prof.id, dia, hora + 1))
          continue;
        if (!_cumpleHorasMuertas(prof, dia, [hora, hora + 1])) continue;

        final clase1 = _crearClase(grupo, materiaId, prof.id, dia, hora, 2, 1);
        final clase2 = _crearClase(
          grupo,
          materiaId,
          prof.id,
          dia,
          hora + 1,
          2,
          2,
        );

        horarioGenerado.addAll([clase1, clase2]);
        assignmentsMade += 2;
        return true;
      }
    }

    return false;
  }

  ClaseAsignada _crearClase(
    Grupo grupo,
    String materiaId,
    String profesorId,
    int dia,
    int hora,
    int duracion,
    int bloqueConsecutivo,
  ) {
    final clase = ClaseAsignada(
      grupoId: grupo.id,
      materiaId: materiaId,
      profesorId: profesorId,
      dia: dia,
      hora: hora,
      duracion: duracion,
    );

    clase.bloqueConsecutivo = bloqueConsecutivo;

    return clase;
  }

  List<AsignacionScore> _evaluarCandidatos(
    Grupo grupo,
    String materiaId,
    int dia,
    Profesor? priorizarProfesor,
  ) {
    final candidatos = <AsignacionScore>[];
    final profesoresCandidatos = profesores
        .where((p) => p.materiasQueImparte.contains(materiaId))
        .toList();

    for (var prof in profesoresCandidatos) {
      for (var hora = 0; hora < numHoras; hora++) {
        if (hora == grupo.turnoRecreo) continue;
        if (!prof.disponibilidad[dia][hora]) continue;
        if (_tieneConflicto(grupo.id, prof.id, dia, hora)) continue;
        if (!_cumpleHorasMuertas(prof, dia, [hora])) continue;

        double score = 0;

        if (priorizarProfesor != null && prof.id == priorizarProfesor.id) {
          score += 1000;
        }

        score += (numHoras - hora) * 10;

        final horasMuertas = _calcularHorasMuertas(prof, dia, [hora]);
        score -= horasMuertas * 50;

        final cargaActual = horarioGenerado
            .where((c) => c.profesorId == prof.id)
            .length;
        score -= cargaActual * 5;

        candidatos.add(AsignacionScore(prof, hora, score));
      }
    }

    candidatos.sort((a, b) => b.score.compareTo(a.score));
    return candidatos;
  }

  bool _asignarClase(
    Grupo grupo,
    String materiaId,
    Profesor prof,
    int dia,
    int hora,
    int duracion,
  ) {
    final clase = _crearClase(
      grupo,
      materiaId,
      prof.id,
      dia,
      hora,
      duracion,
      0,
    );

    horarioGenerado.add(clase);
    assignmentsMade++;
    return true;
  }

  bool _tieneConflicto(String grupoId, String profesorId, int dia, int hora) {
    return horarioGenerado.any(
      (clase) =>
          clase.dia == dia &&
          clase.hora == hora &&
          (clase.grupoId == grupoId || clase.profesorId == profesorId),
    );
  }

  bool _cumpleHorasMuertas(Profesor prof, int dia, List<int> nuevasHoras) {
    final horasProfesor = horarioGenerado
        .where((c) => c.profesorId == prof.id && c.dia == dia)
        .map((c) => c.hora)
        .toList();

    horasProfesor.addAll(nuevasHoras);
    horasProfesor.sort();

    if (horasProfesor.isEmpty || horasProfesor.length == 1) return true;

    int horasMuertas = 0;
    for (var i = 1; i < horasProfesor.length; i++) {
      horasMuertas += (horasProfesor[i] - horasProfesor[i - 1] - 1);
    }

    final maxPermitido = (prof.maxHorasMuertas ?? maxHorasMuertasDefault);

    // Ser más flexible: permitir hasta el doble en situaciones críticas
    final limiteFlexible = maxPermitido * 2;

    return horasMuertas <= limiteFlexible;
  }

  int _calcularHorasMuertas(Profesor prof, int dia, List<int> nuevasHoras) {
    final horasProfesor = horarioGenerado
        .where((c) => c.profesorId == prof.id && c.dia == dia)
        .map((c) => c.hora)
        .toList();

    horasProfesor.addAll(nuevasHoras);
    horasProfesor.sort();

    int horasMuertas = 0;
    for (var i = 1; i < horasProfesor.length; i++) {
      horasMuertas += (horasProfesor[i] - horasProfesor[i - 1] - 1);
    }

    return horasMuertas;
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
      totalAssignments += grupo.horasPorMateria.values.fold(0, (a, b) => a + b);
    }
  }

  String? _validarDisponibilidad() {
    // Validar que hay suficientes slots totales
    int totalSlots = 0;
    for (var prof in profesores) {
      for (var dia in prof.disponibilidad) {
        for (var hora in dia) {
          if (hora) totalSlots++;
        }
      }
    }

    if (totalSlots < totalAssignments) {
      return 'Slots disponibles: $totalSlots < Requeridos: $totalAssignments';
    }

    // Validar que cada materia de cada grupo tiene al menos un profesor
    for (var grupo in grupos) {
      for (var materiaId in grupo.horasPorMateria.keys) {
        final tieneProfesor = profesores.any(
          (p) => p.materiasQueImparte.contains(materiaId),
        );
        if (!tieneProfesor) {
          final materia = materias.firstWhere(
            (m) => m.id == materiaId,
            orElse: () => Materia(
              id: materiaId,
              nombre: materiaId,
              colorValue: 0xFF9E9E9E, // Color gris por defecto
            ),
          );
          return 'Grupo ${grupo.id}: No hay profesor para materia "${materia.nombre}"';
        }
      }
    }

    return null;
  }

  bool _necesitaAsignacion(Grupo grupo, String materiaId) {
    return _horasRestantes(grupo.id, materiaId) > 0;
  }

  int _horasRestantes(String grupoId, String materiaId) {
    return horasRestantes[grupoId]?[materiaId] ?? 0;
  }

  void _actualizarHorasRestantes(
    String grupoId,
    String materiaId, {
    int cantidad = 1,
  }) {
    final restantes = horasRestantes[grupoId]?[materiaId] ?? 0;
    horasRestantes[grupoId]![materiaId] = (restantes - cantidad).clamp(0, 999);
  }

  int _contarHorasHoy(String grupoId, String materiaId, int dia) {
    return horarioGenerado
        .where(
          (c) =>
              c.grupoId == grupoId && c.materiaId == materiaId && c.dia == dia,
        )
        .length;
  }

  Map<String, dynamic> _generarEstadisticas() {
    final stats = <String, dynamic>{};

    final horasPorProfesor = <String, int>{};
    for (var clase in horarioGenerado) {
      horasPorProfesor[clase.profesorId] =
          (horasPorProfesor[clase.profesorId] ?? 0) + 1;
    }

    stats['horasPorProfesor'] = horasPorProfesor;
    stats['totalClasesAsignadas'] = horarioGenerado.length;
    stats['clasesEnBloque'] = horarioGenerado
        .where((c) => c.duracion == 2)
        .length;

    return stats;
  }
}

// ============================================================================
// FUNCIÓN PARA LANZAR EL ISOLATE CON MANEJO DE ERRORES
// ============================================================================

Future<Map<String, dynamic>> generarHorario(Map<String, dynamic> data) async {
  print('Iniciando generación de horario');

  // Validación previa antes de lanzar el isolate
  if (data.isEmpty) {
    return {'error': 'Los datos de entrada están vacíos'};
  }

  final receivePort = ReceivePort();

  try {
    // Lanzar isolate
    print('Lanzando isolate...');
    final isolate = await Isolate.spawn(
      _generarHorarioEnIsolate,
      _IsolateParams(receivePort.sendPort, data),
    );

    // Escuchar resultado con timeout
    print(' Esperando resultado...');
    final result = await receivePort.first.timeout(
      Duration(seconds: 60),
      onTimeout: () {
        print(' Timeout alcanzado');
        isolate.kill(priority: Isolate.immediate);
        throw Exception('Timeout: La generación tomó más de 60 segundos');
      },
    );

    // Matar el isolate al terminar
    isolate.kill(priority: Isolate.immediate);

    if (result is Map<String, dynamic>) {
      if (result.containsKey('error')) {
        print(' Error desde isolate: ${result['error']}');
        return result;
      }
      print('Horario generado exitosamente');
      return result;
    }

    throw Exception(
      'Resultado inválido desde el Isolate: ${result.runtimeType}',
    );
  } catch (e, stack) {
    print('ERROR en generarHorario: $e\n$stack');
    return {
      'error': 'Error al generar horario: $e',
      'stackTrace': stack.toString(),
    };
  } finally {
    receivePort.close();
  }
}
