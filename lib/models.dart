import 'dart:ui'; // Para la clase Color de Flutter

// ⭐ CONSTANTES DE HORARIO (deben estar disponibles para ClaseAsignada)
const List<String> HORARIOS_INICIO = [
  '7:00', '7:50', '8:40', '9:30', '10:20', '11:10', '12:00', '12:50',
];
const List<String> HORARIOS_FIN = [
  '7:50', '8:40', '9:30', '10:20', '11:10', '12:00', '12:50', '13:20',
];

// Clase para representar una materia
class Materia {
  String id;
  String nombre;
  int colorValue;
  int prioridad;

  Color get color => Color(colorValue);

  Materia({
    required this.id,
    required this.nombre,
    required this.colorValue,
    this.prioridad = 1,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'nombre': nombre,
    'color': colorValue,
    'prioridad': prioridad,
  };

  factory Materia.fromJson(Map<String, dynamic> json) => Materia(
    id: json['id'],
    nombre: json['nombre'],
    colorValue: json['color'],
    prioridad: json['prioridad'] ?? 1,
  );
}

// Clase para representar un profesor
class Profesor {
  String id;
  String nombre;
  List<String> materiasQueImparte;
  List<List<bool>> disponibilidad;
  int maxHorasMuertas;

  Profesor({
    required this.id,
    required this.nombre,
    required this.materiasQueImparte,
    this.maxHorasMuertas = 2,
    List<List<bool>>? disponibilidad,
  }) : disponibilidad = disponibilidad ?? List.generate(5, (_) => List.filled(8, true));

  Map<String, dynamic> toJson() => {
    'id': id,
    'nombre': nombre,
    'materiasQueImparte': materiasQueImparte,
    'disponibilidad': disponibilidad,
    'maxHorasMuertas': maxHorasMuertas,
  };

  factory Profesor.fromJson(Map<String, dynamic> json) {
    List<List<bool>> disponibilidadData = (json['disponibilidad'] as List<dynamic>?)
        ?.map((day) => List<bool>.from(day as List<dynamic>))
        .toList() ?? List.generate(5, (_) => List.filled(8, true));

    return Profesor(
      id: json['id'],
      nombre: json['nombre'],
      materiasQueImparte: List<String>.from(json['materiasQueImparte']),
      maxHorasMuertas: json['maxHorasMuertas'] ?? 2,
      disponibilidad: disponibilidadData,
    );
  }
}

// Clase para representar un grupo
class Grupo {
  String id;
  String nombre;
  Map<String, int> horasPorMateria;
  int turnoRecreo;
  int grado;

  Grupo({
    required this.id,
    required this.nombre,
    required this.horasPorMateria,
    this.turnoRecreo = 1,
    this.grado = 1,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'nombre': nombre,
    'horasPorMateria': horasPorMateria,
    'turnoRecreo': turnoRecreo,
    'grado': grado,
  };

  factory Grupo.fromJson(Map<String, dynamic> json) => Grupo(
    id: json['id'],
    nombre: json['nombre'],
    horasPorMateria: Map<String, int>.from(json['horasPorMateria']),
    turnoRecreo: json['turnoRecreo'] ?? 1,
    grado: json['grado'] ?? 1,
  );
}

// ⭐ Clase para representar una clase asignada en el horario - MEJORADA
class ClaseAsignada {
  String materiaId;
  String profesorId;
  String grupoId;
  int dia;
  int hora;
  int duracion;
  int bloqueConsecutivo;

  ClaseAsignada({
    required this.materiaId,
    required this.profesorId,
    required this.grupoId,
    required this.dia,
    required this.hora,
    this.duracion = 1,
    this.bloqueConsecutivo = 0,
  });

  // ⭐ NUEVOS GETTERS: Horarios formateados
  String get horarioInicio {
    if (hora >= 0 && hora < HORARIOS_INICIO.length) {
      return HORARIOS_INICIO[hora];
    }
    return 'Hora inválida';
  }

  String get horarioFin {
    final horaFinal = hora + duracion - 1;
    if (horaFinal >= 0 && horaFinal < HORARIOS_FIN.length) {
      return HORARIOS_FIN[horaFinal];
    }
    return 'Hora inválida';
  }

  String get horarioCompleto => '$horarioInicio - $horarioFin';

  String get diaNombre {
    const dias = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes'];
    if (dia >= 0 && dia < dias.length) {
      return dias[dia];
    }
    return 'Día inválido';
  }

  // MÉTODO toJson ACTUALIZADO con todos los campos de horario
  Map<String, dynamic> toJson() => {
    'materiaId': materiaId,
    'profesorId': profesorId,
    'grupoId': grupoId,
    'dia': dia,
    'diaNombre': diaNombre,
    'hora': hora,
    'duracion': duracion,
    'horarioInicio': horarioInicio,
    'horarioFin': horarioFin,
    'horario': horarioCompleto,
    'bloqueConsecutivo': bloqueConsecutivo,
  };

  factory ClaseAsignada.fromJson(Map<String, dynamic> json) => ClaseAsignada(
    materiaId: json['materiaId'],
    profesorId: json['profesorId'],
    grupoId: json['grupoId'],
    dia: json['dia'],
    hora: json['hora'],
    duracion: json['duracion'] ?? 1,
    bloqueConsecutivo: json['bloqueConsecutivo'] ?? 0,
  );
}

class Asignacion {
  String materiaId;
  String grupoId;
  int horasRequeridas;
  int horasAsignadas;
  List<String> profesoresDisponibles;
  double dificultad;

  Asignacion({
    required this.materiaId,
    required this.grupoId,
    required this.horasRequeridas,
    this.horasAsignadas = 0,
    required this.profesoresDisponibles,
    this.dificultad = 0.0,
  });

  Map<String, dynamic> toJson() => {
    'materiaId': materiaId,
    'grupoId': grupoId,
    'horasRequeridas': horasRequeridas,
    'horasAsignadas': horasAsignadas,
    'profesoresDisponibles': profesoresDisponibles,
    'dificultad': dificultad,
  };

  factory Asignacion.fromJson(Map<String, dynamic> json) => Asignacion(
    materiaId: json['materiaId'],
    grupoId: json['grupoId'],
    horasRequeridas: json['horasRequeridas'],
    horasAsignadas: json['horasAsignadas'] ?? 0,
    profesoresDisponibles: List<String>.from(json['profesoresDisponibles']),
    dificultad: (json['dificultad'] ?? 0.0).toDouble(),
  );
}

class ConfiguracionSistema {
  String institucion;
  String cicloEscolar;
  List<Materia> materias;
  List<Profesor> profesores;
  List<Grupo> grupos;
  List<ClaseAsignada> horarioGenerado;
  DateTime fechaCreacion;

  ConfiguracionSistema({
    required this.institucion,
    required this.cicloEscolar,
    required this.materias,
    required this.profesores,
    required this.grupos,
    required this.horarioGenerado,
    DateTime? fechaCreacion,
  }) : fechaCreacion = fechaCreacion ?? DateTime.now();

  Map<String, dynamic> toJson() => {
    'institucion': institucion,
    'cicloEscolar': cicloEscolar,
    'materias': materias.map((m) => m.toJson()).toList(),
    'profesores': profesores.map((p) => p.toJson()).toList(),
    'grupos': grupos.map((g) => g.toJson()).toList(),
    'horarioGenerado': horarioGenerado.map((h) => h.toJson()).toList(),
    'fechaCreacion': fechaCreacion.toIso8601String(),
  };

  factory ConfiguracionSistema.fromJson(Map<String, dynamic> json) {
    final fechaCreacionString = json['fechaCreacion'];
    final fechaCreacion = fechaCreacionString != null
        ? DateTime.tryParse(fechaCreacionString)
        : DateTime.now();

    return ConfiguracionSistema(
      institucion: json['institucion'],
      cicloEscolar: json['cicloEscolar'],
      materias: (json['materias'] as List)
          .map((m) => Materia.fromJson(m))
          .toList(),
      profesores: (json['profesores'] as List)
          .map((p) => Profesor.fromJson(p))
          .toList(),
      grupos: (json['grupos'] as List)
          .map((g) => Grupo.fromJson(g))
          .toList(),
      horarioGenerado: (json['horarioGenerado'] as List)
          .map((h) => ClaseAsignada.fromJson(h))
          .toList(),
      fechaCreacion: fechaCreacion,
    );
  }
}