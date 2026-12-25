enum HealthGender { woman, man, other, undisclosed }

enum FitnessGoal { general, strength, endurance, weightManagement }

enum FitnessLevel { beginner, someExperience, regular }

enum ExerciseEquipment { none, basic, gym }

enum MovementLimit { none, jointOrMobility, healthCondition }

class HealthProfile {
  const HealthProfile({
    required this.heightCm,
    required this.weightKg,
    required this.age,
    required this.gender,
    this.goal = FitnessGoal.general,
    this.level = FitnessLevel.beginner,
    this.daysPerWeek = 3,
    this.sessionMinutes = 30,
    this.equipment = ExerciseEquipment.none,
    this.movementLimit = MovementLimit.none,
  });

  final double heightCm;
  final double weightKg;
  final int age;
  final HealthGender gender;
  final FitnessGoal goal;
  final FitnessLevel level;
  final int daysPerWeek;
  final int sessionMinutes;
  final ExerciseEquipment equipment;
  final MovementLimit movementLimit;

  double get bmi {
    final heightMeters = heightCm / 100;
    return weightKg / (heightMeters * heightMeters);
  }
}

class ActivityDay {
  const ActivityDay({
    required this.label,
    required this.activity,
    this.isRest = false,
  });

  final String label;
  final String activity;
  final bool isRest;
}

class HealthPlan {
  const HealthPlan({
    required this.title,
    required this.summary,
    required this.days,
    required this.caution,
    this.bmiLabel,
  });

  final String title;
  final String summary;
  final List<ActivityDay> days;
  final String caution;
  final String? bmiLabel;
}

class HealthCoach {
  HealthCoach._();

  static HealthPlan createPlan(HealthProfile profile) {
    final isMinor = profile.age < 18;
    final isOlderAdult = profile.age >= 65;
    final goal = isMinor && profile.goal == FitnessGoal.weightManagement
        ? FitnessGoal.general
        : profile.goal;
    final bmiLabel = isMinor ? null : _bmiLabel(profile.bmi);
    final lowImpact =
        isOlderAdult || profile.movementLimit != MovementLimit.none;
    final gentle =
        profile.level == FitnessLevel.beginner ||
        isOlderAdult ||
        profile.movementLimit != MovementLimit.none;
    final goalLabel = switch (goal) {
      FitnessGoal.general => 'duy trì vận động cân bằng',
      FitnessGoal.strength => 'phát triển sức mạnh từ từ',
      FitnessGoal.endurance => 'xây dựng sức bền',
      FitnessGoal.weightManagement => 'hỗ trợ mục tiêu quản lý cân nặng',
    };
    final intensity = gentle ? 'nhẹ, nói chuyện được khi tập' : 'vừa sức';
    final minutes = profile.sessionMinutes;
    final cardio = _cardioActivity(
      profile,
      goal,
      lowImpact,
      intensity,
      minutes,
    );
    final strength = _strengthActivity(profile, lowImpact, intensity, minutes);
    final balance =
        'Bài tập thăng bằng và linh hoạt $minutes phút, cạnh điểm tựa';

    final days = _buildWeek(profile, goal, cardio, strength, balance);
    final title = isMinor
        ? 'Vận động vui và đều đặn'
        : isOlderAdult
        ? 'Sức bền, thăng bằng và linh hoạt'
        : switch (goal) {
            FitnessGoal.general => 'Kế hoạch vận động cân bằng',
            FitnessGoal.strength => 'Kế hoạch phát triển sức mạnh',
            FitnessGoal.endurance => 'Kế hoạch xây dựng sức bền',
            FitnessGoal.weightManagement => 'Kế hoạch vận động đều đặn',
          };

    final caution = switch (profile.movementLimit) {
      MovementLimit.jointOrMobility =>
        'Lộ trình đã ưu tiên vận động ít va chạm. Chỉ tập trong phạm vi '
            'không làm đau tăng; nếu đau kéo dài, hãy hỏi nhân viên y tế.',
      MovementLimit.healthCondition =>
        'Vì bạn có tình trạng sức khỏe cần lưu ý, hãy hỏi nhân viên y tế '
            'xem các hoạt động này có phù hợp trước khi bắt đầu.',
      MovementLimit.none when isMinor =>
        'Nếu bạn dưới 18 tuổi, hãy trao đổi với phụ huynh hoặc người hướng '
            'dẫn. BMI người lớn không dùng để đánh giá người dưới 18 tuổi.',
      MovementLimit.none when isOlderAdult =>
        'Ưu tiên điểm tựa khi tập thăng bằng. Nếu có bệnh nền hoặc mới tập '
            'trở lại, hãy hỏi nhân viên y tế về mức độ phù hợp.',
      _ =>
        'Đây là gợi ý vận động chung. Dừng tập nếu đau ngực, choáng, khó '
            'thở bất thường hoặc đau tăng; khi cần, hãy hỏi nhân viên y tế.',
    };

    final summary =
        'Mục tiêu: $goalLabel. ${profile.daysPerWeek} buổi mỗi tuần, '
        '$minutes phút mỗi buổi, mức $intensity. '
        '${_equipmentSummary(profile.equipment)}';

    return HealthPlan(
      title: title,
      summary: summary,
      days: days,
      caution: caution,
      bmiLabel: bmiLabel,
    );
  }

  static String _bmiLabel(double bmi) => switch (bmi) {
    < 18.5 => 'Thấp hơn khoảng tham khảo người lớn',
    < 23 => 'Trong khoảng tham khảo người lớn',
    // WHO đề nghị mốc cần chú ý sớm hơn cho người châu Á: 23 thay vì 25.
    < 25 =>
      'Trong khoảng tham khảo quốc tế, nhưng vượt mốc 23 cho người châu Á',
    _ => 'Cao hơn khoảng tham khảo người lớn',
  };

  static String _equipmentSummary(ExerciseEquipment equipment) =>
      switch (equipment) {
        ExerciseEquipment.none => 'Không cần dụng cụ.',
        ExerciseEquipment.basic =>
          'Có thể dùng thảm, dây kháng lực hoặc tạ nhẹ.',
        ExerciseEquipment.gym => 'Có thể tập với máy hoặc tạ tại phòng tập.',
      };

  static String _cardioActivity(
    HealthProfile profile,
    FitnessGoal goal,
    bool lowImpact,
    String intensity,
    int minutes,
  ) {
    final activity = lowImpact
        ? 'Đi bộ trên mặt phẳng hoặc đạp xe nhẹ'
        : goal == FitnessGoal.endurance
        ? 'Đi bộ nhanh, đạp xe hoặc nhảy theo nhạc'
        : 'Đi bộ nhanh hoặc đạp xe';
    return '$activity $minutes phút, mức $intensity';
  }

  static String _strengthActivity(
    HealthProfile profile,
    bool lowImpact,
    String intensity,
    int minutes,
  ) {
    final exercise = lowImpact
        ? 'Bài sức mạnh ít va chạm, có điểm tựa và trong biên độ thoải mái'
        : switch (profile.equipment) {
            ExerciseEquipment.none =>
              'Ngồi-đứng khỏi ghế, chống đẩy tường và nâng bắp chân',
            ExerciseEquipment.basic =>
              'Bài toàn thân với dây kháng lực hoặc tạ nhẹ',
            ExerciseEquipment.gym => 'Bài toàn thân với máy hoặc tạ mức nhẹ',
          };
    final levelHint = profile.level == FitnessLevel.regular && !lowImpact
        ? '2-3 hiệp, nghỉ giữa hiệp'
        : '1-2 hiệp, nghỉ khi cần';
    return '$exercise $minutes phút, $levelHint, mức $intensity';
  }

  static List<ActivityDay> _buildWeek(
    HealthProfile profile,
    FitnessGoal goal,
    String cardio,
    String strength,
    String balance,
  ) {
    const labels = [
      'Thứ Hai',
      'Thứ Ba',
      'Thứ Tư',
      'Thứ Năm',
      'Thứ Sáu',
      'Thứ Bảy',
      'Chủ Nhật',
    ];
    const workoutDaysByCount = {
      2: [0, 4],
      3: [0, 2, 5],
      4: [0, 2, 4, 6],
      5: [0, 1, 3, 4, 6],
      6: [0, 1, 2, 4, 5, 6],
      7: [0, 1, 2, 3, 4, 5, 6],
    };
    final selectedDays =
        workoutDaysByCount[profile.daysPerWeek] ?? workoutDaysByCount[3]!;
    final workoutNumber = {
      for (var i = 0; i < selectedDays.length; i++) selectedDays[i]: i,
    };

    return [
      for (var day = 0; day < labels.length; day++)
        if (!workoutNumber.containsKey(day))
          ActivityDay(label: labels[day], activity: 'Nghỉ ngơi', isRest: true)
        else
          ActivityDay(
            label: labels[day],
            activity: _activityForWorkout(
              workoutNumber[day]!,
              profile,
              goal,
              cardio,
              strength,
              balance,
            ),
          ),
    ];
  }

  static String _activityForWorkout(
    int workoutNumber,
    HealthProfile profile,
    FitnessGoal goal,
    String cardio,
    String strength,
    String balance,
  ) {
    if (profile.age >= 65 && workoutNumber == 1) {
      return balance;
    }
    return switch (goal) {
      FitnessGoal.strength => workoutNumber.isEven ? strength : cardio,
      FitnessGoal.endurance => workoutNumber % 3 == 2 ? strength : cardio,
      FitnessGoal.general ||
      FitnessGoal.weightManagement => workoutNumber.isEven ? cardio : strength,
    };
  }
}
