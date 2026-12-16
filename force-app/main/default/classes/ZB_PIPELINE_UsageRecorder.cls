/**
 * Records use of Pipeline in User Custom Application Usage: ONE record per person, per day, for each of PIPELINE (the desktop
 * screen) and PIPELINE MOBILE (the phone screen). Design: AAADESIGN/app-usage-tracking.md. Opens and minutes only (Robert,
 * 2026-12-16). REPORTRA (COVRA repo) reports it.
 *
 * Who calls it: the pipelineAppUse helper, for the pipelineApp and pipelineMobile components. The people being recorded have no
 * access to the object, so every read and write here is system mode. Recording must never get in the way of Pipeline: nothing
 * here throws to its caller.
 */
public without sharing class ZB_PIPELINE_UsageRecorder {
  public static final String DESKTOP = 'PIPELINE';
  public static final String MOBILE = 'PIPELINE MOBILE';
  // The screen sends a minute at a time; anything larger than this in one call is not believed.
  @TestVisible
  private static final Integer MAX_MINUTES_PER_CALL = 5;

  public class UsageException extends Exception {
  }

  /** Pipeline was opened (opened = true), or has been in use for some more minutes. */
  @AuraEnabled
  public static void recordUse(
    Boolean onPhone,
    Boolean opened,
    Integer minutes
  ) {
    Integer opens = opened == true ? 1 : 0;
    Integer mins = minutes == null
      ? 0
      : Math.max(0, Math.min(minutes, MAX_MINUTES_PER_CALL));
    if (opens == 0 && mins == 0) {
      return;
    }
    try {
      String application = onPhone == true ? MOBILE : DESKTOP;
      Id me = UserInfo.getUserId();
      Date today = Date.today(); // the person's own time zone
      String key = me + '|' + application + '|' + String.valueOf(today);
      UserCustomApplicationUsage__c rec = existing(key);
      if (rec == null) {
        UserCustomApplicationUsage__c fresh = new UserCustomApplicationUsage__c(
          User__c = me,
          Application__c = application,
          Usage_Date__c = today,
          Usage_Key__c = key
        );
        addUse(fresh, opens, mins);
        Database.SaveResult made = Database.insert(
          fresh,
          false,
          AccessLevel.SYSTEM_MODE
        );
        if (made.isSuccess()) {
          return;
        }
        rec = existing(key); // a second browser tab made today's record at the same moment: add to that one
        if (rec == null) {
          throw new UsageException(made.getErrors()[0].getMessage());
        }
      }
      addUse(rec, opens, mins);
      update as system rec;
    } catch (Exception e) {
      System.debug(LoggingLevel.WARN, 'Usage not recorded: ' + e.getMessage());
    }
  }

  private static UserCustomApplicationUsage__c existing(String key) {
    List<UserCustomApplicationUsage__c> found = [
      SELECT
        Id,
        Application__c,
        Times_Opened__c,
        First_Opened__c,
        Minutes_In_Use__c
      FROM UserCustomApplicationUsage__c
      WHERE Usage_Key__c = :key
      WITH SYSTEM_MODE
      FOR UPDATE
    ];
    return found.isEmpty() ? null : found[0];
  }

  private static void addUse(
    UserCustomApplicationUsage__c rec,
    Integer opens,
    Integer minutes
  ) {
    // the phone shows only a person's own deals, so seeing any team makes a difference on the desktop only
    rec.Access_Level__c = rec.Application__c == DESKTOP &&
      FeatureManagement.checkPermission('Pipeline_View_Any_Team')
      ? 'Team Viewer'
      : 'User';
    rec.Times_Opened__c = num(rec.Times_Opened__c) + opens;
    if (opens > 0 && rec.First_Opened__c == null) {
      rec.First_Opened__c = Datetime.now();
    }
    rec.Last_Used__c = Datetime.now();
    rec.Minutes_In_Use__c = Math.min(
      num(rec.Minutes_In_Use__c) + minutes,
      1440
    );
  }

  private static Integer num(Decimal d) {
    return d == null ? 0 : d.intValue();
  }
}
