/**
 * Tests ZB_PIPELINE_UsageRecorder: one record per person, per day, for desktop and phone apart, made by people who hold only
 * Pipeline's own permission sets and cannot read the usage object.
 */
@IsTest
private class ZB_PIPELINE_UsageRecorder_Test {
  /** A person on the Minimum Access profile holding only the named permission sets. */
  private static User bare(String alias, Set<String> setNames) {
    String stamp = String.valueOf(System.now().getTime()) + alias;
    User u = new User(
      FirstName = 'Pipe',
      LastName = alias,
      Alias = alias,
      Email = stamp + '@example.com',
      Username = stamp + '@example.com.pipeline',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US',
      LocaleSidKey = 'en_AU',
      TimeZoneSidKey = 'Australia/Sydney',
      ProfileId = [
        SELECT Id
        FROM Profile
        WHERE Name = 'Minimum Access - Salesforce'
        LIMIT 1
      ]
      .Id
    );
    System.runAs(new User(Id = UserInfo.getUserId())) {
      insert u;
      List<PermissionSetAssignment> given = new List<PermissionSetAssignment>();
      for (PermissionSet p : [
        SELECT Id
        FROM PermissionSet
        WHERE Name IN :setNames
      ]) {
        given.add(
          new PermissionSetAssignment(AssigneeId = u.Id, PermissionSetId = p.Id)
        );
      }
      insert given;
    }
    return u;
  }

  private static Map<String, UserCustomApplicationUsage__c> rowsOf(User u) {
    Map<String, UserCustomApplicationUsage__c> rows = new Map<String, UserCustomApplicationUsage__c>();
    for (UserCustomApplicationUsage__c r : [
      SELECT
        Application__c,
        Usage_Date__c,
        Access_Level__c,
        Times_Opened__c,
        Minutes_In_Use__c,
        First_Opened__c
      FROM UserCustomApplicationUsage__c
      WHERE User__c = :u.Id
      WITH SYSTEM_MODE
    ]) {
      System.assert(
        !rows.containsKey(r.Application__c),
        'one record a day for each application'
      );
      rows.put(r.Application__c, r);
    }
    return rows;
  }

  @IsTest
  static void desktopAndPhoneAreCountedApartOnOneRecordADay() {
    User rep = bare('puser', new Set<String>{ 'Pipeline_User' });
    Date today;
    System.runAs(rep) {
      today = Date.today();
      ZB_PIPELINE_UsageRecorder.recordUse(false, true, 0);
      ZB_PIPELINE_UsageRecorder.recordUse(false, false, 1);
      ZB_PIPELINE_UsageRecorder.recordUse(false, false, 500);
      ZB_PIPELINE_UsageRecorder.recordUse(false, false, 0);
      ZB_PIPELINE_UsageRecorder.recordUse(false, true, null);
      ZB_PIPELINE_UsageRecorder.recordUse(true, true, 0);
      ZB_PIPELINE_UsageRecorder.recordUse(true, false, 2);
      System.assert(
        !Schema.sObjectType.UserCustomApplicationUsage__c.isAccessible(),
        'Pipeline users must not be able to read the usage records'
      );
    }
    Map<String, UserCustomApplicationUsage__c> rows = rowsOf(rep);
    System.assertEquals(2, rows.size());
    UserCustomApplicationUsage__c desk = rows.get('PIPELINE');
    System.assertEquals(today, desk.Usage_Date__c);
    System.assertEquals('User', desk.Access_Level__c);
    System.assertEquals(2, desk.Times_Opened__c);
    System.assertEquals(
      1 + ZB_PIPELINE_UsageRecorder.MAX_MINUTES_PER_CALL,
      desk.Minutes_In_Use__c
    );
    System.assertNotEquals(null, desk.First_Opened__c);
    UserCustomApplicationUsage__c phone = rows.get('PIPELINE MOBILE');
    System.assertEquals(1, phone.Times_Opened__c);
    System.assertEquals(2, phone.Minutes_In_Use__c);
  }

  @IsTest
  static void aTeamViewerIsRecordedAsOneOnTheDesktopOnly() {
    User viewer = bare(
      'pview',
      new Set<String>{ 'Pipeline_User', 'Pipeline_Team_Viewer' }
    );
    System.runAs(viewer) {
      ZB_PIPELINE_UsageRecorder.recordUse(false, true, 0);
      ZB_PIPELINE_UsageRecorder.recordUse(true, true, 0);
    }
    Map<String, UserCustomApplicationUsage__c> rows = rowsOf(viewer);
    System.assertEquals('Team Viewer', rows.get('PIPELINE').Access_Level__c);
    System.assertEquals('User', rows.get('PIPELINE MOBILE').Access_Level__c);
  }
}
