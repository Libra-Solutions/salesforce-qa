/**
 * Flow action used by XVA_Log_Activity to pick the record type for a new Task or Event.
 * Returns the first preferred record type the running user can use (e.g. Log_Call, then
 * Log_Call_Provider), falling back to the user's default record type. Provider Sales users
 * can only use the Provider record types.
 */
public with sharing class XVA_GetActivityRecordType {
    public class Request {
        @InvocableVariable(label='Object API Name' description='Task or Event.' required=true)
        public String objectApiName;

        @InvocableVariable(label='Preferred Record Types' description='Comma-separated record type developer names, in order of preference (e.g. Log_Call,Log_Call_Provider).' required=true)
        public String preferredDeveloperNames;
    }

    public class Result {
        @InvocableVariable(label='Record Type Id' description='Null when the user has no usable record type besides Master.')
        public String recordTypeId;

        @InvocableVariable(label='Record Type Developer Name')
        public String developerName;

        @InvocableVariable(label='Is Provider Record Type' description='True when the chosen record type is a Provider one.')
        public Boolean isProvider = false;
    }

    @InvocableMethod(label='XVA Get Activity Record Type' description='Returns the first preferred record type the running user can use, else their default.' category='Activities')
    public static List<Result> getRecordType(List<Request> requests) {
        List<Result> results = new List<Result>();
        for (Request request : requests) {
            results.add(choose(request.objectApiName, request.preferredDeveloperNames));
        }
        return results;
    }

    private static Result choose(String objectApiName, String preferredCsv) {
        List<String> preferred = new List<String>();
        for (String name : String.isBlank(preferredCsv) ? new List<String>() : preferredCsv.split(',')) {
            if (String.isNotBlank(name)) {
                preferred.add(name.trim());
            }
        }
        Schema.DescribeSObjectResult describe = Schema.describeSObjects(new List<String>{ objectApiName })[0];
        Map<String, Schema.RecordTypeInfo> infos = describe.getRecordTypeInfosByDeveloperName();

        Schema.RecordTypeInfo chosen;
        for (String developerName : preferred) {
            Schema.RecordTypeInfo info = infos.get(developerName);
            if (info != null && info.isActive() && info.isAvailable()) {
                chosen = info;
                break;
            }
        }
        if (chosen == null) {
            for (Schema.RecordTypeInfo info : infos.values()) {
                if (info.isDefaultRecordTypeMapping() && info.isAvailable() && !info.isMaster()) {
                    chosen = info;
                    break;
                }
            }
        }

        Result result = new Result();
        if (chosen != null) {
            result.recordTypeId = chosen.getRecordTypeId();
            result.developerName = chosen.getDeveloperName();
            result.isProvider = result.developerName.containsIgnoreCase('Provider');
        }
        return result;
    }
}