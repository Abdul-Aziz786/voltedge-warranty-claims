// Aborts the project's scheduled jobs so a deploy that recompiles Apex can run.
// Afterwards: sf apex run -o voltedge -f scripts/apex/schedule-jobs.apex
for (CronTrigger job : [SELECT Id, CronJobDetail.Name FROM CronTrigger WHERE CronJobDetail.JobType = '7']) {
    System.abortJob(job.Id);
    System.debug('Aborted: ' + job.CronJobDetail.Name);
}
