import 'dart:ui'; // Para la clase Color de Flutter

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

// Clase para representar una clase asignada en el horario
class ClaseAsignada {
  String materiaId;
  String profesorId;
  String grupoId;
  int dia;
  int hora;
  int duracion;

  // 👈 NUEVO: Para rastrear si esta clase es parte de un bloque de 2 horas
  int bloqueConsecutivo = 0; // 0 = sola, 1 = primera hora de bloque, 2 = segunda hora de bloque

  ClaseAsignada({
    required this.materiaId,
    required this.profesorId,
    required this.grupoId,
    required this.dia,
    required this.hora,
    this.duracion = 1,
  });

  Map<String, dynamic> toJson() => {
    'materiaId': materiaId,
    'profesorId': profesorId,
    'grupoId': grupoId,
    'dia': dia,
    'hora': hora,
    'duracion': duracion,
  };

  factory ClaseAsignada.fromJson(Map<String, dynamic> json) => ClaseAsignada(
    materiaId: json['materiaId'],
    profesorId: json['profesorId'],
    grupoId: json['grupoId'],
    dia: json['dia'],
    hora: json['hora'],
    duracion: json['duracion'] ?? 1,
  );
}

class Asignacion {
  String materiaId;
  String grupoId;
  int horasRequeridas;
  int horasAsignadas;
  List<String> profesoresDisponibles;
  double dificultad; // Para priorización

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
        : DateTime.now(); // fallback seguro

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
