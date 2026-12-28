import 'package:flutter/material.dart';

import '../ai/health_coach.dart';
import '../database/local_db.dart';
import '../services/settings_service.dart';
import '../services/undo.dart';
import '../widgets/undo_bar.dart';
import '../widgets/workout_schedule_sheet.dart';

class HealthPlanScreen extends StatefulWidget {
  const HealthPlanScreen({super.key});

  @override
  State<HealthPlanScreen> createState() => _HealthPlanScreenState();
}

class _HealthPlanScreenState extends State<HealthPlanScreen> {
  final _formKey = GlobalKey<FormState>();
  final _heightController = TextEditingController();
  final _weightController = TextEditingController();
  final _ageController = TextEditingController();
  HealthGender _gender = HealthGender.undisclosed;
  FitnessGoal _goal = FitnessGoal.general;
  FitnessLevel _level = FitnessLevel.beginner;
  int _daysPerWeek = 3;
  int _sessionMinutes = 30;
  ExerciseEquipment _equipment = ExerciseEquipment.none;
  MovementLimit _movementLimit = MovementLimit.none;
  HealthPlan? _plan;
  HealthProfile? _profile;
  bool _isSaving = false;
  // Hỏi người dùng có muốn thêm lịch tập vào công việc không.
  bool _offerTasks = true;

  @override
  void initState() {
    super.initState();
    final profile = SettingsService.healthProfile;
    if (profile != null) {
      _fill(profile);
    }
  }

  void _fill(HealthProfile profile) {
    _profile = profile;
    _plan = HealthCoach.createPlan(profile);
    _heightController.text = _formatNumber(profile.heightCm);
    _weightController.text = _formatNumber(profile.weightKg);
    _ageController.text = '${profile.age}';
    _gender = profile.gender;
    _goal = profile.goal;
    _level = profile.level;
    _daysPerWeek = profile.daysPerWeek;
    _sessionMinutes = profile.sessionMinutes;
    _equipment = profile.equipment;
    _movementLimit = profile.movementLimit;
  }

  @override
  void dispose() {
    _heightController.dispose();
    _weightController.dispose();
    _ageController.dispose();
    super.dispose();
  }

  String _formatNumber(double value) =>
      value == value.roundToDouble() ? value.toInt().toString() : '$value';

  double? _parseNumber(String? value) =>
      double.tryParse((value ?? '').trim().replaceAll(',', '.'));

  String? _validateHeight(String? value) {
    final height = _parseNumber(value);
    if (height == null || height < 100 || height > 240) {
      return 'Nhập chiều cao từ 100 đến 240 cm';
    }
    return null;
  }

  String? _validateWeight(String? value) {
    final weight = _parseNumber(value);
    if (weight == null || weight < 25 || weight > 300) {
      return 'Nhập cân nặng từ 25 đến 300 kg';
    }
    return null;
  }

  String? _validateAge(String? value) {
    final age = int.tryParse((value ?? '').trim());
    if (age == null || age < 13 || age > 100) {
      return 'Nhập tuổi từ 13 đến 100';
    }
    return null;
  }

  Future<void> _createPlan() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final profile = HealthProfile(
      heightCm: _parseNumber(_heightController.text)!,
      weightKg: _parseNumber(_weightController.text)!,
      age: int.parse(_ageController.text.trim()),
      gender: _gender,
      goal: _goal,
      level: _level,
      daysPerWeek: _daysPerWeek,
      sessionMinutes: _sessionMinutes,
      equipment: _equipment,
      movementLimit: _movementLimit,
    );
    setState(() => _isSaving = true);
    // Có hồ sơ mới rồi thì không được lấy lại hồ sơ vừa xóa đè lên.
    ScaffoldMessenger.of(context).clearSnackBars();
    await SettingsService.saveHealthProfile(profile);
    if (!mounted) {
      return;
    }
    setState(() {
      _profile = profile;
      _plan = HealthCoach.createPlan(profile);
      _offerTasks = true;
      _isSaving = false;
    });
  }

  Future<void> _clearProfile() async {
    final deleted = _profile!;
    await SettingsService.clearHealthProfile();
    if (!mounted) {
      return;
    }
    setState(() {
      _heightController.clear();
      _weightController.clear();
      _ageController.clear();
      _gender = HealthGender.undisclosed;
      _goal = FitnessGoal.general;
      _level = FitnessLevel.beginner;
      _daysPerWeek = 3;
      _sessionMinutes = 30;
      _equipment = ExerciseEquipment.none;
      _movementLimit = MovementLimit.none;
      _profile = null;
      _plan = null;
    });
    showUndo(
      ScaffoldMessenger.of(context),
      'Đã xóa hồ sơ sức khỏe',
      Undo(() async {
        await SettingsService.saveHealthProfile(deleted);
        // Có thể đã về trang chính, nơi thẻ "Hôm nay" cần tính lại.
        LocalDb.notifyExternalChange();
      }),
      onUndone: () {
        if (mounted) {
          setState(() => _fill(deleted));
        }
      },
    );
  }

  Future<void> _openSchedule(HealthPlan plan) async {
    final ids = await showWorkoutScheduleSheet(
      context,
      plan: plan,
      sessionMinutes: _profile!.sessionMinutes,
    );
    if (!mounted || ids == null) {
      return;
    }
    setState(() => _offerTasks = false);
    showUndo(
      ScaffoldMessenger.of(context),
      'Đã thêm ${ids.length} buổi tập vào công việc',
      Undo.createdTasks(ids),
      onUndone: () {
        if (mounted) {
          setState(() => _offerTasks = true);
        }
      },
    );
  }

  Widget _taskOffer(HealthPlan plan) {
    if (!_offerTasks) {
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => setState(() => _offerTasks = true),
          icon: const Icon(Icons.add_task_rounded),
          label: const Text('Thêm lịch tập vào công việc'),
        ),
      );
    }
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Thêm lịch tập vào danh sách công việc?',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            const Text(
              'Mỗi buổi tập trong 7 ngày tới sẽ thành một công việc. Trước khi '
              'thêm, bạn sẽ thấy buổi nào trùng với công việc đã có.',
              style: TextStyle(height: 1.4),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => setState(() => _offerTasks = false),
                  child: const Text('Không'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () => _openSchedule(plan),
                  child: const Text('Có, xem lịch'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _genderLabel(HealthGender gender) => switch (gender) {
    HealthGender.woman => 'Nữ',
    HealthGender.man => 'Nam',
    HealthGender.other => 'Khác',
    HealthGender.undisclosed => 'Không muốn trả lời',
  };

  String _goalLabel(FitnessGoal goal) => switch (goal) {
    FitnessGoal.general => 'Khỏe và vận động đều',
    FitnessGoal.strength => 'Tăng sức mạnh',
    FitnessGoal.endurance => 'Tăng sức bền',
    FitnessGoal.weightManagement => 'Quản lý cân nặng',
  };

  String _levelLabel(FitnessLevel level) => switch (level) {
    FitnessLevel.beginner => 'Mới bắt đầu',
    FitnessLevel.someExperience => 'Đã tập đôi khi',
    FitnessLevel.regular => 'Tập thường xuyên',
  };

  String _equipmentLabel(ExerciseEquipment equipment) => switch (equipment) {
    ExerciseEquipment.none => 'Không có dụng cụ',
    ExerciseEquipment.basic => 'Thảm, dây hoặc tạ nhẹ',
    ExerciseEquipment.gym => 'Có phòng tập/máy tập',
  };

  String _movementLimitLabel(MovementLimit limit) => switch (limit) {
    MovementLimit.none => 'Không có hạn chế đã biết',
    MovementLimit.jointOrMobility => 'Đau khớp hoặc hạn chế vận động',
    MovementLimit.healthCondition => 'Có vấn đề sức khỏe cần lưu ý',
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7F8),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF5F7F8),
        title: const Text('Lộ trình vận động'),
        actions: [
          if (_profile != null)
            IconButton(
              tooltip: 'Xóa hồ sơ sức khỏe',
              onPressed: _clearProfile,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            const Text(
              'Một kế hoạch vừa sức, bắt đầu từ hiện tại.',
              style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              'Nhập vài thông tin cơ bản để tạo lịch vận động 7 ngày. '
              'Hồ sơ chỉ lưu trên thiết bị này.',
              style: TextStyle(color: Colors.grey.shade700, height: 1.4),
            ),
            const SizedBox(height: 18),
            Form(
              key: _formKey,
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _heightController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Chiều cao',
                            suffixText: 'cm',
                            filled: true,
                            fillColor: Colors.white,
                          ),
                          validator: _validateHeight,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _weightController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'Cân nặng',
                            suffixText: 'kg',
                            filled: true,
                            fillColor: Colors.white,
                          ),
                          validator: _validateWeight,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _ageController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Tuổi',
                            suffixText: 'năm',
                            filled: true,
                            fillColor: Colors.white,
                          ),
                          validator: _validateAge,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<HealthGender>(
                          initialValue: _gender,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Giới tính',
                            filled: true,
                            fillColor: Colors.white,
                          ),
                          selectedItemBuilder: (context) => HealthGender.values
                              .map(
                                (gender) => Align(
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    _genderLabel(gender),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              )
                              .toList(),
                          items: HealthGender.values
                              .map(
                                (gender) => DropdownMenuItem(
                                  value: gender,
                                  child: Text(_genderLabel(gender)),
                                ),
                              )
                              .toList(),
                          onChanged: (gender) {
                            if (gender != null) {
                              setState(() => _gender = gender);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<FitnessGoal>(
                    initialValue: _goal,
                    decoration: const InputDecoration(
                      labelText: 'Mục tiêu',
                      filled: true,
                      fillColor: Colors.white,
                    ),
                    items: FitnessGoal.values
                        .map(
                          (goal) => DropdownMenuItem(
                            value: goal,
                            child: Text(_goalLabel(goal)),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _goal = value);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<FitnessLevel>(
                    initialValue: _level,
                    decoration: const InputDecoration(
                      labelText: 'Mức độ hiện tại',
                      filled: true,
                      fillColor: Colors.white,
                    ),
                    items: FitnessLevel.values
                        .map(
                          (level) => DropdownMenuItem(
                            value: level,
                            child: Text(_levelLabel(level)),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _level = value);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: _daysPerWeek,
                          decoration: const InputDecoration(
                            labelText: 'Buổi mỗi tuần',
                            filled: true,
                            fillColor: Colors.white,
                          ),
                          items: [2, 3, 4, 5, 6]
                              .map(
                                (count) => DropdownMenuItem(
                                  value: count,
                                  child: Text('$count buổi'),
                                ),
                              )
                              .toList(),
                          onChanged: (value) {
                            if (value != null) {
                              setState(() => _daysPerWeek = value);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<int>(
                          initialValue: _sessionMinutes,
                          decoration: const InputDecoration(
                            labelText: 'Thời lượng',
                            filled: true,
                            fillColor: Colors.white,
                          ),
                          items: [10, 15, 20, 30, 45, 60]
                              .map(
                                (minutes) => DropdownMenuItem(
                                  value: minutes,
                                  child: Text('$minutes phút'),
                                ),
                              )
                              .toList(),
                          onChanged: (value) {
                            if (value != null) {
                              setState(() => _sessionMinutes = value);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<ExerciseEquipment>(
                    initialValue: _equipment,
                    decoration: const InputDecoration(
                      labelText: 'Dụng cụ sẵn có',
                      filled: true,
                      fillColor: Colors.white,
                    ),
                    items: ExerciseEquipment.values
                        .map(
                          (equipment) => DropdownMenuItem(
                            value: equipment,
                            child: Text(_equipmentLabel(equipment)),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _equipment = value);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<MovementLimit>(
                    initialValue: _movementLimit,
                    decoration: const InputDecoration(
                      labelText: 'Hạn chế vận động',
                      filled: true,
                      fillColor: Colors.white,
                    ),
                    items: MovementLimit.values
                        .map(
                          (limit) => DropdownMenuItem(
                            value: limit,
                            child: Text(_movementLimitLabel(limit)),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _movementLimit = value);
                      }
                    },
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: _isSaving ? null : _createPlan,
                      icon: const Icon(Icons.auto_awesome_rounded),
                      label: Text(
                        _isSaving ? 'Đang tạo...' : 'Tạo lộ trình của tôi',
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_plan case final plan?) ...[
              const SizedBox(height: 20),
              if (_profile!.age >= 18)
                Card(
                  margin: EdgeInsets.zero,
                  elevation: 0,
                  child: ListTile(
                    leading: const Icon(
                      Icons.monitor_weight_outlined,
                      color: Color(0xFF176B87),
                    ),
                    title: Text(
                      'BMI tham khảo: ${_profile!.bmi.toStringAsFixed(1)}',
                    ),
                    subtitle: Text(plan.bmiLabel!),
                  ),
                ),
              const SizedBox(height: 12),
              Card(
                margin: EdgeInsets.zero,
                elevation: 0,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        plan.title,
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(plan.summary),
                      const Divider(height: 24),
                      for (final day in plan.days)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: Text(
                            day.label,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(day.activity),
                          leading: Icon(
                            day.isRest
                                ? Icons.weekend_outlined
                                : Icons.directions_walk_rounded,
                            color: const Color(0xFF25855A),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _taskOffer(plan),
              const SizedBox(height: 12),
              Card(
                margin: EdgeInsets.zero,
                elevation: 0,
                color: const Color(0xFFE8F2F1),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    '${plan.caution}\n\n'
                    'Đây là gợi ý vận động chung, không thay thế tư vấn y tế. '
                    'Giới tính được lưu trong hồ sơ nhưng không dùng để phân '
                    'biệt bài tập trong phiên bản này.',
                    style: const TextStyle(height: 1.4),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
