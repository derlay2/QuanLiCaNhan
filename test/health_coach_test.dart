import 'package:flutter_test/flutter_test.dart';
import 'package:quan_ly_ca_nhan/ai/health_coach.dart';

void main() {
  const profile = HealthProfile(
    heightCm: 170,
    weightKg: 65,
    age: 30,
    gender: HealthGender.woman,
  );

  test('tinh BMI va tao ke hoach nguoi truong thanh', () {
    expect(profile.bmi, closeTo(22.49, 0.01));

    final plan = HealthCoach.createPlan(profile);

    expect(plan.days, hasLength(7));
    expect(plan.bmiLabel, 'Trong khoảng tham khảo người lớn');
    expect(plan.days.last.activity, 'Nghỉ ngơi');
  });

  test('khong ap dung khoang BMI nguoi lon cho nguoi duoi 18 tuoi', () {
    final plan = HealthCoach.createPlan(
      const HealthProfile(
        heightCm: 160,
        weightKg: 50,
        age: 16,
        gender: HealthGender.other,
      ),
    );

    expect(plan.bmiLabel, isNull);
    expect(plan.caution, contains('phụ huynh'));
  });

  test('ke hoach tuoi cao co bai tap thang bang', () {
    final plan = HealthCoach.createPlan(
      const HealthProfile(
        heightCm: 165,
        weightKg: 70,
        age: 70,
        gender: HealthGender.undisclosed,
      ),
    );

    expect(plan.title, contains('thăng bằng'));
    expect(plan.days.any((day) => day.activity.contains('thăng bằng')), isTrue);
  });

  test('muc tieu dung cu so buoi va thoi luong thay doi ke hoach', () {
    const strengthProfile = HealthProfile(
      heightCm: 170,
      weightKg: 65,
      age: 30,
      gender: HealthGender.woman,
      goal: FitnessGoal.strength,
      level: FitnessLevel.regular,
      daysPerWeek: 5,
      sessionMinutes: 45,
      equipment: ExerciseEquipment.gym,
    );

    final generalPlan = HealthCoach.createPlan(profile);
    final strengthPlan = HealthCoach.createPlan(strengthProfile);
    final trainingDays = strengthPlan.days.where((day) => !day.isRest);

    expect(generalPlan.days.where((day) => !day.isRest), hasLength(3));
    expect(trainingDays, hasLength(5));
    expect(strengthPlan.title, contains('sức mạnh'));
    expect(
      strengthPlan.days.any(
        (day) =>
            day.activity.contains('máy hoặc tạ') &&
            day.activity.contains('45 phút'),
      ),
      isTrue,
    );
  });

  test(
    'muc tieu quan ly can nang khong tao ke hoach giam can cho tre vi thanh nien',
    () {
      final plan = HealthCoach.createPlan(
        const HealthProfile(
          heightCm: 160,
          weightKg: 50,
          age: 16,
          gender: HealthGender.other,
          goal: FitnessGoal.weightManagement,
        ),
      );

      expect(plan.summary, contains('duy trì vận động cân bằng'));
      expect(plan.summary, isNot(contains('quản lý cân nặng')));
    },
  );
}
