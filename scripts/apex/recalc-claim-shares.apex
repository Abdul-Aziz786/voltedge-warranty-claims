// Runs the claim share recalculation now (it also runs nightly at 3:00). Safe to re-run: only wrong or missing
// shares change. Check the result in Setup > Apex Jobs, then Error_Log__c for any claim that couldn't be shared.
Id jobId = Database.executeBatch(new ClaimShareRecalcBatch(), 200);
System.debug('Started ClaimShareRecalcBatch: ' + jobId);
