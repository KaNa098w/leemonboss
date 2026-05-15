enum DashboardPeriod {
  today('today', 'Сегодня'),
  week('week', 'Неделя'),
  month('month', 'Месяц'),
  date('date', 'Дата'),
  custom('custom', 'Диапазон');

  const DashboardPeriod(this.queryValue, this.title);

  final String queryValue;
  final String title;
}
