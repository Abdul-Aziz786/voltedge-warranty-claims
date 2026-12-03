/**
 * Regression guard for the portals: the sites' unauthenticated guest users must not reach data or Apex.
 * Someone ticking "Read" on a guest profile in Setup makes this fail in CI.
 */
@IsTest
private class GuestAccessTest {
  private static final String GUEST_LICENSE = 'Guest User License';

  @IsTest
  static void guestProfiles_haveNoObjectAccess() {
    List<ObjectPermissions> granted = [
      SELECT Parent.Profile.Name, SobjectType
      FROM ObjectPermissions
      WHERE
        Parent.Profile.UserLicense.Name = :GUEST_LICENSE
        AND PermissionsRead = TRUE
    ];
    Assert.areEqual(
      0,
      granted.size(),
      'Guest users must not read any object: ' + granted
    );
  }

  @IsTest
  static void guestProfiles_cannotCallApexOrApi() {
    List<SetupEntityAccess> apex = [
      SELECT Parent.Profile.Name, SetupEntityId
      FROM SetupEntityAccess
      WHERE
        Parent.Profile.UserLicense.Name = :GUEST_LICENSE
        AND SetupEntityType = 'ApexClass'
    ];
    Assert.areEqual(
      0,
      apex.size(),
      'No Apex class may be callable by guests: ' + apex
    );
    Assert.areEqual(
      0,
      [
        SELECT COUNT()
        FROM Profile
        WHERE
          UserLicense.Name = :GUEST_LICENSE
          AND (PermissionsApiEnabled = TRUE
          OR PermissionsRunFlow = TRUE)
      ],
      'Guests have no API access and cannot run flows'
    );
  }
}
