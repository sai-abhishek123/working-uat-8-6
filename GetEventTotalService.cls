@RestResource(urlMapping='/api/csis/geteventtotal/*')
global with sharing class GetEventTotalService {
    @HttpGet
    global static void doGet() {
        RestRequest req = RestContext.request;
        RestResponse res = RestContext.response;
        
        String eventIdValue = req.requestURI.substring(req.requestURI.lastIndexOf('/') + 1);
        
        if (String.isBlank(eventIdValue)) {
            res.statusCode = 400;
            res.responseBody = Blob.valueOf('{"error":"Missing Event_ID"}');
            return;
        }
        
        conference360__Event__c evt;
        try {
            evt = [
                SELECT 
                    Event_ID__c,
                    conference360__Registered__c,
                    conference360__Total__c,
                    conference360__Balance_Due__c
                FROM conference360__Event__c
                WHERE Event_ID__c = :eventIdValue
                LIMIT 1
            ];
        } catch (Exception e) {
            res.statusCode = 404;
            res.responseBody = Blob.valueOf('{"error":"Event not found"}');
            return;
        }
        
        Map<String, Object> output = new Map<String, Object>{
            'EventID'            => evt.Event_ID__c,
            'RegAttend'          => evt.conference360__Registered__c,
            'RegOrderTotal'      => evt.conference360__Total__c,
            'RegOrderAmtDue'     => evt.conference360__Balance_Due__c
        };
        
        String jsonOutput = JSON.serialize(output);
        res.statusCode = 200;
        res.addHeader('Content-Type', 'application/json');
        res.responseBody = Blob.valueOf(jsonOutput);
    }
}