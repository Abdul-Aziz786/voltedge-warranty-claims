// Schedules VoltEdge background jobs. Run once per org: sf apex run -f scripts/apex/schedule-jobs.apex -o voltedge
// Safe to re-run: skips jobs that are already scheduled.
Set<String> existing = new Set<String>();
for (CronTrigger ct : [SELECT CronJobDetail.Name FROM CronTrigger WHERE CronJobDetail.JobType = '7']) {
    existing.add(ct.CronJobDetail.Name);
}
if (!existing.contains(ClaimSlaEscalationBatch.JOB_NAME)) {
    ClaimSlaEscalationBatch.scheduleHourly();
}
if (!existing.contains(ProductDefectBatch.JOB_NAME)) {
    ProductDefectBatch.scheduleNightly();
}
if (!existing.contains(ClaimShareRecalcBatch.JOB_NAME)) {
    ClaimShareRecalcBatch.scheduleNightly();
}
System.debug('Scheduled jobs: ' + [SELECT CronJobDetail.Name, NextFireTime FROM CronTrigger WHERE CronJobDetail.JobType = '7']);
