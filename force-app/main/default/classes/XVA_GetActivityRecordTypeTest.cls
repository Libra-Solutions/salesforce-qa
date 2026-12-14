@IsTest
private class XVA_GetActivityRecordTypeTest {
    private static XVA_GetActivityRecordType.Result run(String objectApiName, String preferred) {
        XVA_GetActivityRecordType.Request request = new XVA_GetActivityRecordType.Request();
        request.objectApiName = objectApiName;
        request.preferredDeveloperNames = preferred;
        return XVA_GetActivityRecordType.getRecordType(new List<XVA_GetActivityRecordType.Request>{ request })[0];
    }

    private static Schema.RecordTypeInfo firstAvailable(SObjectType objectType) {
        for (Schema.RecordTypeInfo info : objectType.getDescribe().getRecordTypeInfos()) {
            if (info.isAvailable() && info.isActive() && !info.isMaster()) {
                return info;
            }
        }
        return null;
    }

    private static Schema.RecordTypeInfo userDefault(SObjectType objectType) {
        for (Schema.RecordTypeInfo info : objectType.getDescribe().getRecordTypeInfos()) {
            if (info.isDefaultRecordTypeMapping() && info.isAvailable() && !info.isMaster()) {
                return info;
            }
        }
        return null;
    }

    @IsTest
    static void returnsFirstAvailablePreferredRecordType() {
        Schema.RecordTypeInfo expected = firstAvailable(Task.SObjectType);

        Test.startTest();
        XVA_GetActivityRecordType.Result result = run('Task', 'Not_A_Record_Type, ' + expected?.getDeveloperName());
        Test.stopTest();

        Assert.areEqual(expected?.getRecordTypeId(), result.recordTypeId);
        Assert.areEqual(expected?.getDeveloperName(), result.developerName);
        Assert.areEqual(expected != null && expected.getDeveloperName().containsIgnoreCase('Provider'), result.isProvider);
    }

    @IsTest
    static void fallsBackToUserDefault() {
        Schema.RecordTypeInfo expected = userDefault(Event.SObjectType);

        Test.startTest();
        XVA_GetActivityRecordType.Result result = run('Event', 'Not_A_Record_Type');
        XVA_GetActivityRecordType.Result noPreference = run('Event', null);
        Test.stopTest();

        Assert.areEqual(expected?.getRecordTypeId(), result.recordTypeId);
        Assert.areEqual(result.recordTypeId, noPreference.recordTypeId);
    }
}