import 'dart:convert';
import 'dart:async';
import 'dart:isolate';
import 'schedule_generator.dart';
import 'package:intl/intl.dart';
import 'models.dart';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'file_importer_io.dart';
import 'file_exporter_io.dart';

void main() {
  final fileImporter = getFileImporter();
  final fileExporter = getFileExporter();
  runApp(MyApp(fileImporter: fileImporter, fileExporter: fileExporter));
}

class MyApp extends StatelessWidget {
  final FileImporter fileImporter;
  final FileExporter fileExporter;

  const MyApp({
    super.key,
    required this.fileImporter,
    required this.fileExporter,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Sistema de Horarios SEP',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        visualDensity: VisualDensity.adaptivePlatformDensity,
      ),
      home: HorarioSystem(
        fileImporter: fileImporter,
        fileExporter: fileExporter,
      ),
    );
  }
}

class HorarioSystem extends StatefulWidget {
  final FileImporter fileImporter;
  final FileExporter fileExporter;

  const HorarioSystem({
    super.key,
    required this.fileImporter,
    required this.fileExporter,
  });

  @override
  _HorarioSystemState createState() => _HorarioSystemState();
}

// Clase para pasar parámetros al isolate de forma segura
class _IsolateParams {
  final SendPort sendPort;
  final Map<String, dynamic> data;
  
  _IsolateParams(this.sendPort, this.data);
}

class _HorarioSystemState extends State<HorarioSystem> with TickerProviderStateMixin {
  List<String> diasSemana = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes'];
  List<String> horasClase = [
    '07:00-07:50', // Hora 0
    '07:50-08:40', // Hora 1
    'RECREO 1',    // Hora 2 - Primer turno recreo (8:40-9:10)
    'RECREO 2',    // Hora 3 - Segundo turno recreo (9:30-10:00) 
    '10:00-10:50', // Hora 4
    '10:50-11:40', // Hora 5
    '11:40-12:30', // Hora 6
    '12:30-13:20', // Hora 7
  ];

  List<Materia> materias = [];
  List<Profesor> profesores = [];
  List<Grupo> grupos = [];
  List<ClaseAsignada> horarioGenerado = [];
  
  String institucion = 'ESCUELA SECUNDARIA TÉCNICA No. 1';
  String cicloEscolar = '2024-2025';
  
  int? numeroIntentos; 
  double _progress = 0.0;
  bool isGenerating = false;
  TabController? _tabController;
  String? errorMessage;
  String? successMessage; 
  TabController? _gruposTabController;

  @override
  void initState() {
    super.initState();
    _initializeData();
    _tabController = TabController(length: 5, vsync: this);
    _gruposTabController = TabController(length: 1, vsync: this);
  }

  void _initializeData() {
    materias.addAll([
      Materia(id: 'mat', nombre: 'Matemáticas', colorValue: Colors.blue.value, prioridad: 3),
      Materia(id: 'esp', nombre: 'Español', colorValue: Colors.red.value, prioridad: 3),
      Materia(id: 'cie', nombre: 'Ciencias', colorValue: Colors.green.value, prioridad: 2),
      Materia(id: 'his', nombre: 'Historia', colorValue: Colors.orange.value, prioridad: 2),
      Materia(id: 'geo', nombre: 'Geografía', colorValue: Colors.purple.value, prioridad: 2),
      Materia(id: 'edf', nombre: 'Educación Física', colorValue: Colors.teal.value, prioridad: 1),
      Materia(id: 'ing', nombre: 'Inglés', colorValue: Colors.pink.value, prioridad: 2),
      Materia(id: 'fcv', nombre: 'Formación Cívica', colorValue: Colors.indigo.value, prioridad: 1),
    ]);
    _tabController = TabController(length: 5, vsync: this);
  }

  Future<void> _generarHorarios() async {
    if (isGenerating) return;

    setState(() {
      isGenerating = true;
      _progress = 0.0;
      horarioGenerado.clear();
      errorMessage = null;
      successMessage = null;
    });

    ReceivePort? progressPort;
    StreamSubscription? progressSubscription;
    Completer<Map<String, dynamic>>? completer;

    try {
      if (grupos.isEmpty) throw Exception('No hay grupos configurados');
      if (profesores.isEmpty) throw Exception('No hay profesores configurados');
      if (materias.isEmpty) throw Exception('No hay materias configuradas');

      final dataParaIsolate = {
        'materias': materias.map((m) => m.toJson()).toList(),
        'profesores': profesores.map((p) => p.toJson()).toList(),
        'grupos': grupos.map((g) => g.toJson()).toList(),
      };

      progressPort = ReceivePort();
      completer = Completer<Map<String, dynamic>>();

      // 👇 Solo UN listener para TODO
      progressSubscription = progressPort.listen((message) {
        if (message is int) {
          // Progreso
          setState(() {
            _progress = message / 100.0;
          });
        } else if (message is Map<String, dynamic>) {
          // Resultado final
          if (!completer!.isCompleted) {
            completer.complete(message);
          }
        }
      });

      final isolateData = _IsolateParams(progressPort.sendPort, dataParaIsolate);
      await Isolate.spawn(_generarHorarioEnIsolate, isolateData);

      // Esperar el resultado
      final resultado = await completer.future.timeout(
        Duration(seconds: 60),
        onTimeout: () {
          throw Exception('Tiempo de espera agotado. El algoritmo no respondió en 60 segundos.');
        },
      );

      if (resultado.containsKey('error')) {
        throw Exception(resultado['error']);
      }

      final listaClases = (resultado['horario'] as List)
          .map((c) => ClaseAsignada.fromJson(c))
          .toList();
      final intentos = resultado['intentos'] as int;

      setState(() {
        horarioGenerado = listaClases;
        numeroIntentos = intentos;
        _progress = 1.0;
        if (horarioGenerado.isNotEmpty) {
          successMessage = 'Horario generado exitosamente!';
        } else {
          errorMessage = 'No se pudo generar un horario válido.';
        }
      });

      if (successMessage != null) {
        _mostrarMensaje(successMessage!, Colors.green);
      }

    } catch (e) {
      setState(() {
        errorMessage = 'Error al generar horarios: $e';
      });
      print('Error: $e');
      _mostrarMensaje(errorMessage!, Colors.red);
    } finally {
      progressSubscription?.cancel();
      progressPort?.close();
      setState(() {
        isGenerating = false;
      });
    }
  }

  // Función para el isolate - debe ser función top-level o static
  static void _generarHorarioEnIsolate(_IsolateParams params) async {
    print('Isolate iniciado');
    try {
      // Usar la función startGeneration que ya tienes
      final resultado = startGeneration(params.data);
      print('Enviando resultado');
      // Enviar resultado de vuelta
      params.sendPort.send(resultado);
      
    } catch (e, stack) {
      print('ERROR en isolate: $e\n$stack');
      params.sendPort.send({
        'error': e.toString(),
      });
    }
  }

  String _getHorarioTexto(int horaIndex, int turnoRecreo) {
    if (horaIndex >= 0 && horaIndex < horasClase.length) {
      return horasClase[horaIndex];
    }
    return 'N/A';
  }

  String _convertirAHora(int horaIndex) {
    final horasInicio = [
      '07:00', // Hora 0
      '07:50', // Hora 1
      '08:40', // Hora 2 → inicio del recreo 1 (aunque no se use para clases)
      '09:30', // Hora 3 → inicio del recreo 2
      '10:00', // Hora 4
      '10:50', // Hora 5
      '11:40', // Hora 6
      '12:30', // Hora 7
    ];
    if (horaIndex >= 0 && horaIndex < horasInicio.length) {
      return horasInicio[horaIndex];
    }
    return 'N/A';
  }

  // ⭐ NUEVA FUNCIÓN: Agregar esta función helper en la clase _HorarioSystemState
  String _convertirAHoraFin(int horaIndex) {
    final horasFin = [
      '07:50', // Hora 0 termina
      '08:40', // Hora 1 termina
      '09:10', // Hora 2 → fin del recreo 1 (aunque no se use para clases)
      '10:00', // Hora 3 → fin del recreo 2
      '10:50', // Hora 4 termina
      '11:40', // Hora 5 termina
      '12:30', // Hora 6 termina
      '13:20', // Hora 7 termina
    ];
    if (horaIndex >= 0 && horaIndex < horasFin.length) {
      return horasFin[horaIndex];
    }
    return 'N/A';
  }

  // === FUNCIONES DE RESPALDO Y EXPORTACIÓN === 

  Future<void> _cargarRespaldo() async {
    try {
      final bytes = await widget.fileImporter.pickFile();
      if (bytes == null) {
        _mostrarMensaje('Operación cancelada.', Colors.orange);
        return;
      }

      final jsonString = utf8.decode(bytes);
      final json = jsonDecode(jsonString) as Map<String, dynamic>;
      final configuracion = ConfiguracionSistema.fromJson(json);

      setState(() {
        institucion = configuracion.institucion;
        cicloEscolar = configuracion.cicloEscolar;
        materias = configuracion.materias;
        profesores = configuracion.profesores;
        grupos = configuracion.grupos;
        horarioGenerado = configuracion.horarioGenerado;
      });

      _mostrarMensaje('Respaldo cargado exitosamente.', Colors.green);
    } catch (e) {
      _mostrarMensaje('Error al cargar respaldo: $e', Colors.red);
    }
  }

  Future<void> _guardarRespaldo() async {
    try {
      final configuracion = ConfiguracionSistema(
        institucion: institucion,
        cicloEscolar: cicloEscolar,
        materias: materias,
        profesores: profesores,
        grupos: grupos,
        horarioGenerado: horarioGenerado,
      );

      final jsonString = jsonEncode(configuracion.toJson());
      final bytes = Uint8List.fromList(utf8.encode(jsonString));

      final formattedDate = DateFormat('yyyy-MM-dd_HH-mm-ss').format(DateTime.now());
      final fileName = 'horario_respaldo_$formattedDate.json';

      await widget.fileExporter.saveFile(fileName, bytes);

      _mostrarMensaje('Respaldo guardado exitosamente.', Colors.green);
    } catch (e) {
      _mostrarMensaje('Error al guardar respaldo: $e', Colors.red);
    }
  }

  Future<void> _exportarAExcel() async {
    try {
      if (horarioGenerado.isEmpty) {
        throw Exception('No hay horarios generados para exportar');
      }
      
      // En una implementación real, aquí generarías el archivo Excel
      await Future.delayed(Duration(seconds: 2));
      
      setState(() {
        successMessage = 'Horarios exportados a Excel exitosamente';
      });
      
      _mostrarMensaje(successMessage!, Colors.green);
    } catch (e) {
      setState(() {
        errorMessage = 'Error al exportar: $e';
      });
      _mostrarMensaje(errorMessage!, Colors.red);
    }
  }
  
  void _mostrarMensaje(String mensaje, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(mensaje),
        backgroundColor: color,
        duration: Duration(seconds: 3),
      ),
    );
  }

  // === CRUD PARA MATERIAS ===
  
  void _showMateriaDialog([Materia? materia, int? index]) {
    final nombreController = TextEditingController(text: materia?.nombre ?? '');
    Color selectedColor = materia?.color ?? Colors.blue;
    int prioridad = materia?.prioridad ?? 1;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(materia == null ? 'Nueva Materia' : 'Editar Materia'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nombreController,
                  decoration: InputDecoration(
                    labelText: 'Nombre de la materia',
                    border: OutlineInputBorder(),
                  ),
                ),
                SizedBox(height: 16),
                Text('Prioridad de asignación:', style: TextStyle(fontWeight: FontWeight.bold)),
                SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  initialValue: prioridad,
                  decoration: InputDecoration(
                    border: OutlineInputBorder(),
                    hintText: 'Seleccionar prioridad',
                  ),
                  items: [
                    DropdownMenuItem(value: 1, child: Text('Baja (Educación Física, Artísticas)')),
                    DropdownMenuItem(value: 2, child: Text('Media (Historia, Geografía, Inglés)')),
                    DropdownMenuItem(value: 3, child: Text('Alta (Matemáticas, Español, Ciencias)')),
                  ],
                  onChanged: (value) => setDialogState(() => prioridad = value!),
                ),
                SizedBox(height: 16),
                Text('Color:', style: TextStyle(fontWeight: FontWeight.bold)),
                SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    Colors.blue, Colors.red, Colors.green, Colors.orange,
                    Colors.purple, Colors.teal, Colors.pink, Colors.indigo,
                    Colors.brown, Colors.grey, Colors.cyan, Colors.amber
                  ].map((color) => GestureDetector(
                    onTap: () => setDialogState(() => selectedColor = color),
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: selectedColor == color 
                          ? Border.all(color: Colors.black, width: 3)
                          : null,
                      ),
                    ),
                  )).toList(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () {
                if (nombreController.text.isNotEmpty) {
                  setState(() {
                    if (materia == null) {
                      materias.add(Materia(
                        id: 'mat_${DateTime.now().millisecondsSinceEpoch}',
                        nombre: nombreController.text,
                        colorValue: selectedColor.value,
                        prioridad: prioridad,
                      ));
                    } else if (index != null) {
                      materias[index] = Materia(
                        id: materia.id,
                        nombre: nombreController.text,
                        colorValue: selectedColor.value,
                        prioridad: prioridad,
                      );
                    }
                  });
                  Navigator.pop(context);
                }
              },
              child: Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }

  void _showProfesorDialog([Profesor? profesor, int? index]) {
    final nombreController = TextEditingController(text: profesor?.nombre ?? '');
    List<String> materiasSeleccionadas = List.from(profesor?.materiasQueImparte ?? []);
    int maxHorasMuertas = profesor?.maxHorasMuertas ?? 2;
    
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(profesor == null ? 'Nuevo Profesor' : 'Editar Profesor'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nombreController,
                  decoration: InputDecoration(
                    labelText: 'Nombre del profesor',
                    border: OutlineInputBorder(),
                  ),
                ),
                SizedBox(height: 16),
                Text('Máximo de horas libres entre clases:', style: TextStyle(fontWeight: FontWeight.bold)),
                SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  initialValue: maxHorasMuertas,
                  decoration: InputDecoration(
                    border: OutlineInputBorder(),
                    hintText: 'Horas libres permitidas',
                  ),
                  items: [
                    DropdownMenuItem(value: 0, child: Text('0 - Sin horas libres')),
                    DropdownMenuItem(value: 1, child: Text('1 - Máximo 1 hora libre')),
                    DropdownMenuItem(value: 2, child: Text('2 - Máximo 2 horas libres')),
                    DropdownMenuItem(value: 3, child: Text('3 - Máximo 3 horas libres')),
                  ],
                  onChanged: (value) => setDialogState(() => maxHorasMuertas = value!),
                ),
                SizedBox(height: 16),
                Text('Materias que imparte:', style: TextStyle(fontWeight: FontWeight.bold)),
                SizedBox(height: 8),
                ...materias.map((materia) => CheckboxListTile(
                  title: Text(materia.nombre),
                  subtitle: Text('Prioridad: ${materia.prioridad == 1 ? "Baja" : materia.prioridad == 2 ? "Media" : "Alta"}'),
                  value: materiasSeleccionadas.contains(materia.id),
                  onChanged: (bool? value) {
                    setDialogState(() {
                      if (value == true) {
                        materiasSeleccionadas.add(materia.id);
                      } else {
                        materiasSeleccionadas.remove(materia.id);
                      }
                    });
                  },
                )),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () {
                if (nombreController.text.isNotEmpty && materiasSeleccionadas.isNotEmpty) {
                  setState(() {
                    if (profesor == null) {
                      profesores.add(Profesor(
                        id: 'prof_${DateTime.now().millisecondsSinceEpoch}',
                        nombre: nombreController.text,
                        materiasQueImparte: materiasSeleccionadas,
                        maxHorasMuertas: maxHorasMuertas,
                      ));
                    } else if (index != null) {
                      var nuevoProfesor = Profesor(
                        id: profesor.id,
                        nombre: nombreController.text,
                        materiasQueImparte: materiasSeleccionadas,
                        maxHorasMuertas: maxHorasMuertas,
                      );
                      if (profesor.disponibilidad.isNotEmpty) {
                        nuevoProfesor.disponibilidad = profesor.disponibilidad;
                      }
                      profesores[index] = nuevoProfesor;
                    }
                  });
                  Navigator.pop(context);
                }
              },
              child: Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }

  final Map<String, TextEditingController> _controllers = {};

  void _showGrupoDialog([Grupo? grupo, int? index]) {
    final nombreController = TextEditingController(text: grupo?.nombre ?? '');
    int turnoRecreo = grupo?.turnoRecreo ?? 1;
    int grado = grupo?.grado ?? 1;

    // Limpiar controladores existentes y crear nuevos para las materias actuales
    _controllers.clear();
    for (var materia in materias) {
      _controllers[materia.id] = TextEditingController(
        text: (grupo?.horasPorMateria[materia.id] ?? 0).toString(),
      );
    }

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(grupo == null ? 'Nuevo Grupo' : 'Editar Grupo'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nombreController,
                  decoration: const InputDecoration(
                    labelText: 'Nombre del grupo (ej: 1°A)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),

                // Selector de Grado
                const Text('Grado:', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  initialValue: grado,
                  decoration: const InputDecoration(
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 1, child: Text('1° Grado')),
                    DropdownMenuItem(value: 2, child: Text('2° Grado')),
                    DropdownMenuItem(value: 3, child: Text('3° Grado')),
                  ],
                  onChanged: (value) => setDialogState(() => grado = value!),
                ),
                const SizedBox(height: 16),

                // Selector de Turno
                const Text('Turno de recreo:', style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                RadioListTile<int>(
                  title: const Text('Primer turno (8:40 - 9:10 AM)'),
                  value: 1,
                  groupValue: turnoRecreo,
                  onChanged: (int? value) {
                    setDialogState(() => turnoRecreo = value!);
                  },
                ),
                RadioListTile<int>(
                  title: const Text('Segundo turno (9:30 - 10:00 AM)'),
                  value: 2,
                  groupValue: turnoRecreo,
                  onChanged: (int? value) {
                    setDialogState(() => turnoRecreo = value!);
                  },
                ),

                const SizedBox(height: 16),
                const Text('Horas semanales por materia:',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),

                // Campos dinámicos por materia
                ...materias.map((materia) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        flex: 3,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(materia.nombre),
                            Text(
                              'Prioridad: ${materia.prioridad == 1 ? "Baja" : materia.prioridad == 2 ? "Media" : "Alta"}',
                              style: const TextStyle(fontSize: 10, color: Colors.grey),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: TextField(
                          controller: _controllers[materia.id],
                          decoration: const InputDecoration(
                            border: OutlineInputBorder(),
                            hintText: '0',
                            contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 0),
                          ),
                          keyboardType: TextInputType.number,
                        ),
                      ),
                    ],
                  ),
                )),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () {
                if (nombreController.text.isNotEmpty) {
                  setState(() {
                    final horasMateria = <String, int>{};
                    for (final materia in materias) {
                      final horas = int.tryParse(_controllers[materia.id]?.text ?? '0') ?? 0;
                      if (horas > 0) {
                        horasMateria[materia.id] = horas;
                      }
                    }

                    if (grupo == null) {
                      grupos.add(Grupo(
                        id: 'grupo_${DateTime.now().millisecondsSinceEpoch}',
                        nombre: nombreController.text,
                        horasPorMateria: horasMateria,
                        turnoRecreo: turnoRecreo,
                        grado: grado,
                      ));
                    } else if (index != null) {
                      grupos[index] = Grupo(
                        id: grupo.id,
                        nombre: nombreController.text,
                        horasPorMateria: horasMateria,
                        turnoRecreo: turnoRecreo,
                        grado: grado,
                      );
                    }
                  });
                  Navigator.pop(context);
                }
              },
              child: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }

  void _showDisponibilidadDialog(Profesor profesor) {
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('Disponibilidad - ${profesor.nombre}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    children: [
                      Text('Configuración actual:', style: TextStyle(fontWeight: FontWeight.bold)),
                      SizedBox(height: 8),
                      Text('• Máximo ${profesor.maxHorasMuertas} horas libres entre clases'),
                      Text('• Los recreos se manejan automáticamente'),
                    ],
                  ),
                ),
                SizedBox(height: 16),
                Text('Selecciona los horarios DISPONIBLES:'),
                SizedBox(height: 16),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    border: TableBorder.all(),
                    columnSpacing: 5,
                    columns: [
                      DataColumn(label: Text('Hora', style: TextStyle(fontWeight: FontWeight.bold))),
                      ...diasSemana.map((dia) => DataColumn(
                        label: SizedBox(
                          width: 60,
                          child: Text(dia.substring(0, 3), 
                                     style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                                     textAlign: TextAlign.center),
                        )
                      )),
                    ],
                    rows: List.generate(horasClase.length, (hora) => DataRow(
                      cells: [
                        DataCell(SizedBox(
                          width: 80,
                          child: Text(_getHorarioTexto(hora, 1), 
                                     style: TextStyle(fontSize: 10)),
                        )),
                        ...List.generate(diasSemana.length, (dia) => DataCell(
                          (hora == 2 || hora == 3) 
                            ? SizedBox(
                                width: 60,
                                child: Icon(Icons.local_cafe, 
                                           size: 16, 
                                           color: Colors.grey),
                              )
                            : SizedBox(
                                width: 60,
                                child: Checkbox(
                                  value: profesor.disponibilidad[dia][hora],
                                  onChanged: (bool? value) {
                                    setDialogState(() {
                                      profesor.disponibilidad[dia][hora] = value ?? false;
                                    });
                                  },
                                ),
                              ),
                        )),
                      ],
                    )),
                  ),
                ),
                SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () {
                          setDialogState(() {
                            for (int d = 0; d < 5; d++) {
                              for (int h = 0; h < 8; h++) {
                                if (h != 2 && h != 3) {
                                  profesor.disponibilidad[d][h] = true;
                                }
                              }
                            }
                          });
                        },
                        child: Text('Todas', style: TextStyle(fontSize: 12)),
                      ),
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          setDialogState(() {
                            for (int d = 0; d < 5; d++) {
                              for (int h = 0; h < 8; h++) {
                                if (h != 2 && h != 3) {
                                  profesor.disponibilidad[d][h] = false;
                                }
                              }
                            }
                          });
                        },
                        child: Text('Ninguna', style: TextStyle(fontSize: 12)),
                      ),
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          setDialogState(() {
                            for (int d = 0; d < 5; d++) {
                              for (int h = 0; h < 8; h++) {
                                if (h != 2 && h != 3) {
                                  // Solo horarios de mañana (0,1) y tarde (4,5,6,7)
                                  profesor.disponibilidad[d][h] = (h <= 1) || (h >= 4);
                                }
                              }
                            }
                          });
                        },
                        child: Text('Típico', style: TextStyle(fontSize: 12)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () {
                setState(() {}); 
                Navigator.pop(context);
              },
              child: Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }

  // === CONSTRUCCIÓN DE INTERFACES ===

  Widget _buildConfigTab() {
    return SingleChildScrollView(
      child: Column(
        children: [
          Card(
            margin: const EdgeInsets.all(16),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.school, color: Colors.blue),
                      const SizedBox(width: 8),
                      const Text('Información General', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    decoration: const InputDecoration(
                      labelText: 'Institución',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.business),
                    ),
                    controller: TextEditingController(text: institucion),
                    onChanged: (value) => institucion = value,
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    decoration: const InputDecoration(
                      labelText: 'Ciclo Escolar',
                      border: OutlineInputBorder(),
                      prefixIcon: Icon(Icons.calendar_today),
                    ),
                    controller: TextEditingController(text: cicloEscolar),
                    onChanged: (value) => cicloEscolar = value,
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.blue.shade200),
                    ),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.access_time, color: Colors.blue),
                            SizedBox(width: 8),
                            Text('Jornada Escolar:', style: TextStyle(fontWeight: FontWeight.bold)),
                          ],
                        ),
                        SizedBox(height: 8),
                        Text('• Horario: 7:00 AM - 1:20 PM (6 horas 20 minutos)'),
                        Text('• Recreo Turno 1: 8:40 - 9:10 AM (30 minutos)'),
                        Text('• Recreo Turno 2: 9:30 - 10:00 AM (30 minutos)'),
                        Text('• Duración de clase: 50 minutos'),
                        Text('• Total períodos disponibles: 6 por día'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.backup, color: Colors.green),
                      const SizedBox(width: 8),
                      const Text('Respaldos y Exportación', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _guardarRespaldo,
                          icon: const Icon(Icons.save),
                          label: const Text('Guardar Respaldo'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.blue,
                            foregroundColor: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _cargarRespaldo,
                          icon: const Icon(Icons.upload_file),
                          label: const Text('Cargar Respaldo'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (horarioGenerado.isNotEmpty)
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _exportarAExcel,
                        icon: const Icon(Icons.table_chart),
                        label: const Text('Exportar a Excel'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (isGenerating) // 👈 AQUÍ
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
              child: LinearProgressIndicator(
                value: _progress,
                backgroundColor: Colors.grey.shade200,
                color: Colors.purple,
                minHeight: 6,
              ),
            ),
          if (materias.isNotEmpty || profesores.isNotEmpty || grupos.isNotEmpty)
            Card(
              margin: const EdgeInsets.all(16),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.analytics, color: Colors.orange),
                        const SizedBox(width: 8),
                        const Text('Resumen del Sistema', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(child: _buildStatCard('Materias', materias.length.toString(), Colors.blue)),
                        const SizedBox(width: 8),
                        Expanded(child: _buildStatCard('Profesores', profesores.length.toString(), Colors.green)),
                        const SizedBox(width: 8),
                        Expanded(child: _buildStatCard('Grupos', grupos.length.toString(), Colors.orange)),
                      ],
                    ),
                    if (grupos.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      const Text('Distribución de recreos:', style: TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _buildStatCard('Turno 1\n(8:40-9:10)', 
                                grupos.where((g) => g.turnoRecreo == 1).length.toString(), 
                                Colors.teal),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _buildStatCard('Turno 2\n(9:30-10:00)', 
                                grupos.where((g) => g.turnoRecreo == 2).length.toString(), 
                                Colors.purple),
                          ),
                        ],
                      ),
                    ],
                    if (horarioGenerado.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.green.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.green.shade200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.check_circle, color: Colors.green),
                                const SizedBox(width: 8),
                                const Text('Estado del Horario:', style: TextStyle(fontWeight: FontWeight.bold)),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text('• Total de clases asignadas: ${horarioGenerado.length}'),
                            Text('• Generado con ${numeroIntentos ?? 'N/A'} intentos'),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildStatCard(String title, String value, Color color) {
    Color darkerColor = Color.fromRGBO(
      (color.red * 0.7).round(),
      (color.green * 0.7).round(), 
      (color.blue * 0.7).round(),
      1.0,
    );
    
    return Container(
      padding: EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Column(
        children: [
          Text(value, style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color)),
          Text(title, style: TextStyle(color: darkerColor, fontSize: 11), textAlign: TextAlign.center),
        ],
      ),
    );
  }

  Widget _buildMateriasTab() {
    return Column(
      children: [
        Container(
          padding: EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.blue.shade50,
            border: Border(bottom: BorderSide(color: Colors.blue.shade200)),
          ),
          child: Row(
            children: [
              Icon(Icons.subject, color: Colors.blue),
              SizedBox(width: 8),
              Text('Materias Configuradas', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              Spacer(),
              ElevatedButton.icon(
                onPressed: () => _showMateriaDialog(),
                icon: Icon(Icons.add),
                label: Text('Nueva Materia'),
              ),
            ],
          ),
        ),
        Expanded(
          child: materias.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.subject, size: 64, color: Colors.grey),
                      SizedBox(height: 16),
                      Text('No hay materias configuradas', style: TextStyle(fontSize: 18, color: Colors.grey)),
                      SizedBox(height: 8),
                      Text('Las materias son la base del sistema de horarios',
                           textAlign: TextAlign.center,
                           style: TextStyle(color: Colors.grey)),
                    ],
                  ),
                )
              : ListView.builder(
                  itemCount: materias.length,
                  itemBuilder: (context, index) {
                    var materia = materias[index];
                    String prioridadTexto = materia.prioridad == 1 ? 'Baja' : 
                                          materia.prioridad == 2 ? 'Media' : 'Alta';
                    
                    return Card(
                      margin: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      child: ListTile(
                        leading: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: materia.color,
                            shape: BoxShape.circle,
                          ),
                          child: Center(
                            child: Text(
                              materia.nombre.substring(0, 1).toUpperCase(),
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                        title: Text(materia.nombre, style: TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text('Prioridad de asignación: $prioridadTexto'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              icon: Icon(Icons.edit, color: Colors.blue),
                              onPressed: () => _showMateriaDialog(materia, index),
                            ),
                            IconButton(
                              icon: Icon(Icons.delete, color: Colors.red),
                              onPressed: () {
                                showDialog(
                                  context: context,
                                  builder: (context) => AlertDialog(
                                    title: Text('Eliminar Materia'),
                                    content: Text('¿Está seguro de eliminar ${materia.nombre}?'),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.pop(context),
                                        child: Text('Cancelar'),
                                      ),
                                      ElevatedButton(
                                        onPressed: () {
                                          setState(() {
                                            materias.removeAt(index);
                                          });
                                          Navigator.pop(context);
                                        },
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.red,
                                          foregroundColor: Colors.white,
                                        ),
                                        child: Text('Eliminar'),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildProfesoresTab() {
    return Column(
      children: [
        Container(
          padding: EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.green.shade50,
            border: Border(bottom: BorderSide(color: Colors.green.shade200)),
          ),
          child: Row(
            children: [
              Icon(Icons.people, color: Colors.green),
              SizedBox(width: 8),
              Text('Profesores Configurados', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              Spacer(),
              ElevatedButton.icon(
                onPressed: () => _showProfesorDialog(),
                icon: Icon(Icons.add),
                label: Text('Nuevo Profesor'),
              ),
            ],
          ),
        ),
        Expanded(
          child: profesores.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.people, size: 64, color: Colors.grey),
                      SizedBox(height: 16),
                      Text('No hay profesores configurados', style: TextStyle(fontSize: 18, color: Colors.grey)),
                      SizedBox(height: 8),
                      Text('Los profesores son necesarios para asignar las clases',
                           textAlign: TextAlign.center,
                           style: TextStyle(color: Colors.grey)),
                    ],
                  ),
                )
              : ListView.builder(
                  itemCount: profesores.length,
                  itemBuilder: (context, index) {
                    var profesor = profesores[index];
                    int horasDisponibles = 0;
                    for (int d = 0; d < 5; d++) {
                      for (int h = 0; h < 8; h++) {
                        if (h != 2 && h != 3 && profesor.disponibilidad[d][h]) {
                          horasDisponibles++;
                        }
                      }
                    }
                    
                    return Card(
                      margin: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      child: ExpansionTile(
                        leading: CircleAvatar(
                          backgroundColor: Colors.green,
                          child: Text(profesor.nombre.split(' ').first.substring(0, 1),
                                     style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                        ),
                        title: Text(profesor.nombre, style: TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text('${profesor.materiasQueImparte.length} materias - $horasDisponibles hrs disponibles'),
                        children: [
                          Padding(
                            padding: EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: Colors.blue.shade50,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(Icons.schedule, color: Colors.blue, size: 16),
                                      SizedBox(width: 8),
                                      Text('Máx. ${profesor.maxHorasMuertas} horas libres entre clases',
                                           style: TextStyle(fontWeight: FontWeight.w500)),
                                    ],
                                  ),
                                ),
                                SizedBox(height: 12),
                                Text('Materias que imparte:', style: TextStyle(fontWeight: FontWeight.bold)),
                                SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  children: profesor.materiasQueImparte.map((materiaId) {
                                    var materia = materias.firstWhere((m) => m.id == materiaId, 
                                                                   orElse: () => Materia(id: '', nombre: 'Eliminada', colorValue: Colors.grey.value));
                                    return Chip(
                                      label: Text(materia.nombre, style: TextStyle(fontSize: 11)),
                                      backgroundColor: materia.color.withOpacity(0.2),
                                      side: BorderSide(color: materia.color),
                                    );
                                  }).toList(),
                                ),
                                SizedBox(height: 16),
                                Row(
                                  children: [
                                    Expanded(
                                      child: ElevatedButton.icon(
                                        onPressed: () => _showDisponibilidadDialog(profesor),
                                        icon: Icon(Icons.schedule, size: 16),
                                        label: Text('Disponibilidad', style: TextStyle(fontSize: 12)),
                                      ),
                                    ),
                                    SizedBox(width: 8),
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        onPressed: () => _showProfesorDialog(profesor, index),
                                        icon: Icon(Icons.edit, size: 16),
                                        label: Text('Editar', style: TextStyle(fontSize: 12)),
                                      ),
                                    ),
                                    SizedBox(width: 8),
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        onPressed: () {
                                          showDialog(
                                            context: context,
                                            builder: (context) => AlertDialog(
                                              title: Text('Eliminar Profesor'),
                                              content: Text('¿Está seguro de eliminar a ${profesor.nombre}?'),
                                              actions: [
                                                TextButton(
                                                  onPressed: () => Navigator.pop(context),
                                                  child: Text('Cancelar'),
                                                ),
                                                ElevatedButton(
                                                  onPressed: () {
                                                    setState(() {
                                                      profesores.removeAt(index);
                                                    });
                                                    Navigator.pop(context);
                                                  },
                                                  style: ElevatedButton.styleFrom(
                                                    backgroundColor: Colors.red,
                                                    foregroundColor: Colors.white,
                                                  ),
                                                  child: Text('Eliminar'),
                                                ),
                                              ],
                                            ),
                                          );
                                        },
                                        icon: Icon(Icons.delete, size: 16),
                                        label: Text('Eliminar', style: TextStyle(fontSize: 12)),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: Colors.red,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildGruposTab() {
    return Column(
      children: [
        Container(
          padding: EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.orange.shade50,
            border: Border(bottom: BorderSide(color: Colors.orange.shade200)),
          ),
          child: Row(
            children: [
              Icon(Icons.group, color: Colors.orange),
              SizedBox(width: 8),
              Text('Grupos Configurados', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              Spacer(),
              ElevatedButton.icon(
                onPressed: () => _showGrupoDialog(),
                icon: Icon(Icons.add),
                label: Text('Nuevo Grupo'),
              ),
            ],
          ),
        ),
        Expanded(
          child: grupos.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.group, size: 64, color: Colors.grey),
                      SizedBox(height: 16),
                      Text('No hay grupos configurados', style: TextStyle(fontSize: 18, color: Colors.grey)),
                      SizedBox(height: 8),
                      Text('Los grupos definen qué materias y horarios necesitan',
                           textAlign: TextAlign.center,
                           style: TextStyle(color: Colors.grey)),
                    ],
                  ),
                )
              : ListView.builder(
                  itemCount: grupos.length,
                  itemBuilder: (context, index) {
                    var grupo = grupos[index];
                    int totalHoras = grupo.horasPorMateria.values.fold(0, (a, b) => a + b);
                    String turnoTexto = grupo.turnoRecreo == 1 ? 'Turno 1 (8:40-9:10)' : 'Turno 2 (9:30-10:00)';
                    
                    return Card(
                      margin: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      child: ExpansionTile(
                        leading: CircleAvatar(
                          backgroundColor: grupo.turnoRecreo == 1 ? Colors.teal : Colors.purple,
                          child: Text('${grupo.grado}°', 
                                     style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                        ),
                        title: Text(grupo.nombre, style: TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text('$totalHoras hrs/semana - $turnoTexto'),
                        children: [
                          Padding(
                            padding: EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Container(
                                        padding: EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          color: (grupo.turnoRecreo == 1 ? Colors.teal : Colors.purple).withOpacity(0.1),
                                          borderRadius: BorderRadius.circular(4),
                                          border: Border.all(color: grupo.turnoRecreo == 1 ? Colors.teal : Colors.purple),
                                        ),
                                        child: Row(
                                          children: [
                                            Icon(Icons.schedule, 
                                                 color: grupo.turnoRecreo == 1 ? Colors.teal : Colors.purple,
                                                 size: 16),
                                            SizedBox(width: 8),
                                            Expanded(child: Text('Recreo: $turnoTexto', 
                                                               style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12))),
                                          ],
                                        ),
                                      ),
                                    ),
                                    SizedBox(width: 8),
                                    Container(
                                      padding: EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: Colors.blue.shade50,
                                        borderRadius: BorderRadius.circular(4),
                                        border: Border.all(color: Colors.blue),
                                      ),
                                      child: Text('${grupo.grado}° Grado', 
                                                 style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                    ),
                                  ],
                                ),
                                SizedBox(height: 16),
                                Text('Distribución de horas:', style: TextStyle(fontWeight: FontWeight.bold)),
                                SizedBox(height: 8),
                                ...grupo.horasPorMateria.entries.map((entry) {
                                  var materia = materias.firstWhere((m) => m.id == entry.key, 
                                                                   orElse: () => Materia(id: '', nombre: 'Eliminada', colorValue: Colors.grey.value));
                                  return Container(
                                    margin: EdgeInsets.symmetric(vertical: 2),
                                    padding: EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: materia.color.withOpacity(0.1),
                                      borderRadius: BorderRadius.circular(4),
                                      border: Border.all(color: materia.color.withOpacity(0.3)),
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 20,
                                          height: 20,
                                          decoration: BoxDecoration(
                                            color: materia.color,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        SizedBox(width: 12),
                                        Expanded(child: Text(materia.nombre, style: TextStyle(fontWeight: FontWeight.w500))),
                                        Container(
                                          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: materia.color,
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                          child: Text('${entry.value} hrs', 
                                                     style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11)),
                                        ),
                                      ],
                                    ),
                                  );
                                }),
                                SizedBox(height: 16),
                                Row(
                                  children: [
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        onPressed: () => _showGrupoDialog(grupo, index),
                                        icon: Icon(Icons.edit, size: 16),
                                        label: Text('Editar', style: TextStyle(fontSize: 12)),
                                      ),
                                    ),
                                    SizedBox(width: 8),
                                    Expanded(
                                      child: OutlinedButton.icon(
                                        onPressed: () {
                                          showDialog(
                                            context: context,
                                            builder: (context) => AlertDialog(
                                              title: Text('Eliminar Grupo'),
                                              content: Text('¿Está seguro de eliminar el grupo ${grupo.nombre}?'),
                                              actions: [
                                                TextButton(
                                                  onPressed: () => Navigator.pop(context),
                                                  child: Text('Cancelar'),
                                                ),
                                                ElevatedButton(
                                                  onPressed: () {
                                                    setState(() {
                                                      grupos.removeAt(index);
                                                    });
                                                    Navigator.pop(context);
                                                  },
                                                  style: ElevatedButton.styleFrom(
                                                    backgroundColor: Colors.red,
                                                    foregroundColor: Colors.white,
                                                  ),
                                                  child: Text('Eliminar'),
                                                ),
                                              ],
                                            ),
                                          );
                                        },
                                        icon: Icon(Icons.delete, size: 16),
                                        label: Text('Eliminar', style: TextStyle(fontSize: 12)),
                                        style: OutlinedButton.styleFrom(
                                          foregroundColor: Colors.red,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildHorarioTable(String grupoId) {
    var grupo = grupos.firstWhere((g) => g.id == grupoId);
    var clasesGrupo = horarioGenerado.where((c) => c.grupoId == grupoId).toList();

    // Agrupar clases por materia
    Map<String, List<ClaseAsignada>> clasesPorMateria = {};
    for (var clase in clasesGrupo) {
      clasesPorMateria.putIfAbsent(clase.materiaId, () => []).add(clase);
    }

    // Crear lista de materias del grupo (con horas/semana)
    var materiasDelGrupo = <Map<String, dynamic>>[];
    int totalHoras = 0;
    for (var entry in grupo.horasPorMateria.entries) {
      var materiaId = entry.key;
      var horasSemana = entry.value;
      totalHoras += horasSemana;
      var materia = materias.firstWhere((m) => m.id == materiaId, orElse: () => Materia(id: '', nombre: 'Materia eliminada', colorValue: Colors.grey.value));
      var clases = clasesPorMateria[materiaId] ?? [];
      
      // Obtener docente (si hay clases asignadas)
      String docenteNombre = '';
      if (clases.isNotEmpty) {
        var profesor = profesores.firstWhere((p) => p.id == clases[0].profesorId, orElse: () => Profesor(id: '', nombre: 'Sin asignar', materiasQueImparte: [], maxHorasMuertas: 0));
        docenteNombre = profesor.nombre;
      }

      materiasDelGrupo.add({
        'materia': materia,
        'horasSemana': horasSemana,
        'clases': clases,
        'docente': docenteNombre,
      });
    }

    return SingleChildScrollView(
      child: Container(
        margin: EdgeInsets.all(16),
        child: Column(
          children: [
            // Encabezado del grupo
            Container(
              width: double.infinity,
              padding: EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Colors.blue.shade100, Colors.blue.shade50],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black12,
                    blurRadius: 4,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Text(
                    institucion,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                    textAlign: TextAlign.center,
                  ),
                  SizedBox(height: 8),
                  Text('HORARIO DE CLASES - ${grupo.nombre}', 
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  Text('Ciclo Escolar: $cicloEscolar', 
                      style: TextStyle(fontSize: 12)),
                  SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: (grupo.turnoRecreo == 1 ? Colors.teal : Colors.purple).withOpacity(0.2),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: grupo.turnoRecreo == 1 ? Colors.teal : Colors.purple),
                        ),
                        child: Text(
                          'Recreo: ${grupo.turnoRecreo == 1 ? "Turno 1 (8:40-9:10)" : "Turno 2 (9:30-10:00)"}',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: grupo.turnoRecreo == 1 ? Colors.teal.shade700 : Colors.purple.shade700,
                          ),
                        ),
                      ),
                      SizedBox(width: 8),
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.blue.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.blue),
                        ),
                        child: Text(
                          '${grupo.grado}° Grado',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: Colors.blue.shade700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            SizedBox(height: 16),

            // Tabla en formato CONALEP
            Card(
              elevation: 4,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Table(
                  border: TableBorder.all(color: Colors.grey.shade300),
                  columnWidths: const {
                    0: FixedColumnWidth(220), // Módulos
                    1: FixedColumnWidth(60),  // H/S/M
                    2: FixedColumnWidth(100), // Lunes
                    3: FixedColumnWidth(100), // Martes
                    4: FixedColumnWidth(100), // Miércoles
                    5: FixedColumnWidth(100), // Jueves
                    6: FixedColumnWidth(100), // Viernes
                    7: FixedColumnWidth(180), // Docente
                  },
                  children: [
                    // Encabezado
                    TableRow(
                      decoration: BoxDecoration(color: Color(0xFFB36C7E)),
                      children: [
                        for (var header in ['MÓDULOS', 'H/S/M', ...diasSemana, 'DOCENTE'])
                          TableCell(
                            child: Padding(
                              padding: EdgeInsets.all(8),
                              child: Text(
                                header,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                  fontSize: 12,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                      ],
                    ),

                    // Filas de materias
                    ...materiasDelGrupo.map((mData) {
                      var materia = mData['materia'] as Materia;
                      var horasSemana = mData['horasSemana'] as int;
                      var clases = mData['clases'] as List<ClaseAsignada>;
                      var docente = mData['docente'] as String;

                      // Agrupar clases por día y formar bloques
                      Map<int, List<ClaseAsignada>> clasesPorDia = {};
                      for (var c in clases) {
                        clasesPorDia.putIfAbsent(c.dia, () => []).add(c);
                      }

                      // === CÓDIGO REEMPLAZADO ===
                      Map<String, String> bloquesPorDia = {};
                      for (int dia = 0; dia < 5; dia++) {
                        var clasesDia = clasesPorDia[dia] ?? [];
                        if (clasesDia.isEmpty) continue;

                        clasesDia.sort((a, b) => a.hora.compareTo(b.hora));
                        List<String> bloques = [];

                        for (int i = 0; i < clasesDia.length; i++) {
                          var c = clasesDia[i];
                          // Solo considerar horas dentro del rango laboral (0-7)
                          if (c.hora < 0 || c.hora > 7) continue;

                          if (i + 1 < clasesDia.length && clasesDia[i + 1].hora == c.hora + 1) {
                            // Bloque de 2 horas
                            bloques.add('${_convertirAHora(c.hora)}\n${_convertirAHora(c.hora + 1)}');
                            i++; // Saltar la siguiente
                          } else {
                            // ⭐ CAMBIO AQUÍ: Agregar hora de inicio Y fin para clases de 1 hora
                            String horaInicio = _convertirAHora(c.hora);
                            String horaFin = _convertirAHoraFin(c.hora);
                            bloques.add('$horaInicio\n$horaFin');
                          }
                        }
                        if (bloques.isNotEmpty) {
                          bloquesPorDia[diasSemana[dia]] = bloques.join('\n');
                        }
                      }
                      // === FIN DEL CÓDIGO REEMPLAZADO ===

                      return TableRow(
                        children: [
                          TableCell(
                            child: Padding(
                              padding: EdgeInsets.all(8),
                              child: Text(materia.nombre, style: TextStyle(fontSize: 12)),
                            ),
                          ),
                          TableCell(
                            child: Padding(
                              padding: EdgeInsets.all(8),
                              child: Text('$horasSemana', style: TextStyle(fontSize: 12), textAlign: TextAlign.center),
                            ),
                          ),
                          ...diasSemana.map((dia) {
                            return TableCell(
                              child: Padding(
                                padding: EdgeInsets.all(8),
                                child: Text(
                                  bloquesPorDia[dia] ?? '',
                                  style: TextStyle(fontSize: 12),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            );
                          }),
                          TableCell(
                            child: Padding(
                              padding: EdgeInsets.all(8),
                              child: Text(docente, style: TextStyle(fontSize: 12)),
                            ),
                          ),
                        ],
                      );
                    }),

                    // Fila de total
                    TableRow(
                      decoration: BoxDecoration(color: Colors.grey.shade100),
                      children: [
                        TableCell(
                          child: Padding(
                            padding: EdgeInsets.all(8),
                            child: Text('TOTAL', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12), textAlign: TextAlign.right),
                          ),
                        ),
                        TableCell(
                          child: Padding(
                            padding: EdgeInsets.all(8),
                            child: Text('$totalHoras', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12), textAlign: TextAlign.center),
                          ),
                        ),
                        ...List.filled(5, TableCell(child: SizedBox())),
                        TableCell(child: SizedBox()),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            SizedBox(height: 16),

            // Sección de recreo y honores
            Container(
              padding: EdgeInsets.all(12),
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey.shade300),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Honores a la Bandera', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        SizedBox(height: 4),
                        Text('7:50-8:20', style: TextStyle(fontSize: 12)),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Receso', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        SizedBox(height: 4),
                        Text(grupo.turnoRecreo == 1 ? '08:40-09:10' : '09:30-10:00', style: TextStyle(fontSize: 12)),
                      ],
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Cada 15 días', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                        SizedBox(height: 4),
                        Text(grupo.turnoRecreo == 1 ? '08:40-09:10' : '09:30-10:00', style: TextStyle(fontSize: 12)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHorariosTab() {
    if (horarioGenerado.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.schedule, size: 64, color: Colors.grey),
            SizedBox(height: 16),
            Text(
              'No hay horarios generados',
              style: TextStyle(fontSize: 18, color: Colors.grey),
            ),
            SizedBox(height: 8),
            Text(
              'Configura materias, profesores y grupos, luego genera los horarios',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey),
            ),
            SizedBox(height: 24),
            if (errorMessage != null) ...[
              SizedBox(height: 24),
              Container(
                padding: EdgeInsets.all(16),
                margin: EdgeInsets.symmetric(horizontal: 32),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  border: Border.all(color: Colors.red.shade300),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  children: [
                    Icon(Icons.error, color: Colors.red, size: 32),
                    SizedBox(height: 8),
                    Text('Error en la generación:', 
                        style: TextStyle(fontWeight: FontWeight.bold, color: Colors.red.shade700)),
                    SizedBox(height: 4),
                    Text(errorMessage!, 
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.red.shade700)),
                  ],
                ),
              ),
            ],
          ],
        ),
      );
    }

    if (grupos.isEmpty) return Center(child: Text('No hay grupos'));

    // Inicializa el controlador de grupos si no existe o cambió el tamaño
    if (_gruposTabController == null || _gruposTabController!.length != grupos.length) {
      _gruposTabController?.dispose();
      _gruposTabController = TabController(length: grupos.length, vsync: this);
    }

    return Column(
      children: [
        if (grupos.length > 1)
          Container(
            color: Colors.green.shade50,
            child: TabBar(
              controller: _gruposTabController,
              isScrollable: true,
              tabs: grupos.map((g) => Tab(text: g.nombre)).toList(),
            ),
          ),
        Expanded(
          child: TabBarView(
            controller: _gruposTabController,
            children: grupos.map((g) => _buildHorarioTable(g.id)).toList(),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Icon(Icons.school, color: Colors.white),
            SizedBox(width: 8),
            Text('Sistema de Horarios SEP'),
          ],
        ),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
        elevation: 2,
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          tabs: [
            Tab(icon: Icon(Icons.dashboard), text: 'Inicio'),
            Tab(icon: Icon(Icons.subject), text: 'Materias'),
            Tab(icon: Icon(Icons.people), text: 'Profesores'),
            Tab(icon: Icon(Icons.group), text: 'Grupos'),
            Tab(icon: Icon(Icons.schedule), text: 'Horarios'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildConfigTab(),
          _buildMateriasTab(),
          _buildProfesoresTab(),
          _buildGruposTab(),
          _buildHorariosTab(),
        ],
      ),
      floatingActionButton: _buildFloatingActionButtons(),
    );
  }

  Widget _buildFloatingActionButtons() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        if (horarioGenerado.isNotEmpty && _tabController?.index != 4)
          FloatingActionButton(
            heroTag: "view_horarios",
            onPressed: () {
              _tabController?.animateTo(4);
            },
            backgroundColor: Colors.green,
            foregroundColor: Colors.white,
            mini: true,
            child: Icon(Icons.schedule),
          ),
        if (horarioGenerado.isNotEmpty && _tabController?.index != 4) 
          SizedBox(height: 8),
        
        // Botón principal condicionado según la pestaña actual
        if (_tabController?.index == 0) // Pestaña de Inicio
          _buildMainGenerateButton()
        else if (_tabController?.index == 1) // Pestaña de Materias
          FloatingActionButton.extended(
            heroTag: "add_materia",
            onPressed: () => _showMateriaDialog(),
            icon: Icon(Icons.add),
            label: Text('Nueva Materia'),
            backgroundColor: Colors.blue,
            foregroundColor: Colors.white,
          )
        else if (_tabController?.index == 2) // Pestaña de Profesores
          FloatingActionButton.extended(
            heroTag: "add_profesor",
            onPressed: () => _showProfesorDialog(),
            icon: Icon(Icons.add),
            label: Text('Nuevo Profesor'),
            backgroundColor: Colors.green,
            foregroundColor: Colors.white,
          )
        else if (_tabController?.index == 3) // Pestaña de Grupos
          FloatingActionButton.extended(
            heroTag: "add_grupo",
            onPressed: () => _showGrupoDialog(),
            icon: Icon(Icons.add),
            label: Text('Nuevo Grupo'),
            backgroundColor: Colors.orange,
            foregroundColor: Colors.white,
          )
        else if (_tabController?.index == 4) // Pestaña de Horarios
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              FloatingActionButton.extended(
                heroTag: "regenerate",
                onPressed: (grupos.isNotEmpty && profesores.isNotEmpty && materias.isNotEmpty && !isGenerating) 
                  ? _generarHorarios 
                  : null,
                icon: isGenerating 
                  ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Icon(Icons.refresh),
                label: Text(isGenerating ? 'Generando...' : 'Regenerar'),
                backgroundColor: Colors.blue,
                foregroundColor: Colors.white,
              ),
            ],
          ),
      ],
    );
  }

  Widget _buildMainGenerateButton() {
    bool canGenerate = grupos.isNotEmpty && profesores.isNotEmpty && materias.isNotEmpty && !isGenerating;
    
    return FloatingActionButton.extended(
      heroTag: "generate",
      onPressed: canGenerate ? _generarHorarios : null,
      icon: isGenerating 
        ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
        : Icon(Icons.auto_awesome),
      label: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(isGenerating ? 'Generando...' : 'Generar Horarios'),
          if (isGenerating && numeroIntentos != null)
            Text('Intento $numeroIntentos', style: TextStyle(fontSize: 10)),
        ],
      ),
      backgroundColor: canGenerate ? Colors.purple : Colors.grey,
      foregroundColor: Colors.white,
    );
  }

  @override
  void dispose() {
    _tabController?.dispose();
    _gruposTabController?.dispose();
    super.dispose();
  }
}

extension FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull {
    Iterator<T> it = iterator;
    return it.moveNext() ? it.current : null;
  }
}