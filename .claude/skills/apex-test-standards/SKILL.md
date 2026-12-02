---
name: apex-test-standards
description: Rules for writing Apex test classes in this project.
---
- Data from `TestDataFactory` in `@testSetup`; never `SeeAllData=true`.
- Every test asserts behaviour with `Assert.areEqual/isTrue` and a message. No coverage-only tests.
- Per feature: positive, negative, bulk (200 records), and `System.runAs` for each relevant permission set.
- Wrap the action in `Test.startTest()/Test.stopTest()` so async work runs.
- Callouts: `HttpCalloutMock` for success, 4xx/5xx, and timeout.
- Name tests `method_condition_expectedResult`.
