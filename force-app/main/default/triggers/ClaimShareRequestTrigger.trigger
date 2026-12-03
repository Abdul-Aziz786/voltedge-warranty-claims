trigger ClaimShareRequestTrigger on Claim_Share_Request__e(after insert) {
  ClaimSharingService.handleRequests(Trigger.new);
}
