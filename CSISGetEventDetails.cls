@RestResource(urlMapping='/api/csis/geteventdetails/*')
global with sharing class CSISGetEventDetails {
    
    @HttpGet
    global static EventDataResponse getEventById() {
        RestRequest req = RestContext.request;
        RestResponse res = RestContext.response;
        
        String requestURI = req.requestURI;
        String eventId = requestURI.substring(requestURI.lastIndexOf('/') + 1);
        
        EventDataResponse response = new EventDataResponse();
        
        try {
            if (String.isBlank(eventId)) {
                response.success = false;
                response.message = 'EventID is required';
                res.statusCode = 400;
                return response;
            }
            
            List<conference360__Event__c> events = [
                SELECT Id, Event_ID__c, Name, 
                       Department__r.ATP_Id__c,
                       Fiscal_Year__c,
                       conference360__Event_Start_Date__c,
                       conference360__Event_End_Date__c,
                       Course_Offering__r.SectionNumber,
                       conference360__Organizer_Account__r.Computed_ID__c,
                       conference360__Status__c,
                       L3__c,
                       Custom_Event_Page_URL__c
                FROM conference360__Event__c 
                WHERE Event_ID__c = :eventId
                LIMIT 1
            ];
            
            if (events.isEmpty()) {
                response.success = false;
                response.message = 'Event not found with EventID: ' + eventId;
                res.statusCode = 404;
                return response;
            }
            
            EventDataModel eventData = new EventDataModel(events[0]);
            
            response.success = true;
            response.message = 'Event retrieved successfully';
            response.data = eventData;
            res.statusCode = 200;
            
        } catch (Exception ex) {
            response.success = false;
            response.message = 'Error retrieving event: ' + ex.getMessage();
            res.statusCode = 500;
        }
        
        return response;
    }
    
    global class EventDataResponse {
        public Boolean success { get; set; }
        public String message { get; set; }
        public EventDataModel data { get; set; }
        
        public EventDataResponse() {
            this.success = false;
            this.message = '';
            this.data = null;
        }
    }
    
    global class EventDataModel {
        public String EventID { get; set; }
        public String EventDesc { get; set; }
        public String EventClass { get; set; }
        public String EventCategory { get; set; }
        public String EventStartDate { get; set; }
        public String EventEndDate { get; set; }
        public String EventSearch { get; set; }
        public String EventCustomerNumber { get; set; }
        public String EventStatus { get; set; }
        public String L3 { get; set; }
        public String WebAddress { get; set; }
        
        public EventDataModel() {}
        
        public EventDataModel(conference360__Event__c event) {
            this.EventID = event.Event_ID__c;
            this.EventDesc = event.Name;
            this.EventClass = event.Department__r != null ? event.Department__r.ATP_Id__c : '';
            this.EventCategory = event.Fiscal_Year__c;
            this.EventStartDate = event.conference360__Event_Start_Date__c != null ? 
                            Datetime.newInstance(event.conference360__Event_Start_Date__c, Time.newInstance(0, 0, 0, 0)).format('M/d/yyyy h:mm:ss a') : null;
            this.EventEndDate = event.conference360__Event_End_Date__c != null ? 
                            Datetime.newInstance(event.conference360__Event_End_Date__c, Time.newInstance(0, 0, 0, 0)).format('M/d/yyyy h:mm:ss a') : null;
            this.EventSearch = event.Course_Offering__r != null ? event.Course_Offering__r.SectionNumber : '';
            this.EventCustomerNumber = event.conference360__Organizer_Account__r != null ? event.conference360__Organizer_Account__r.Computed_ID__c : '';
            this.EventStatus = getStatusCode(event.conference360__Status__c);
            this.L3 = event.L3__c ? 'YES' : 'NO';
            this.WebAddress = event.Custom_Event_Page_URL__c;
        }
        private String getStatusCode(String status) {
            if (status == null) return '30';
            if (status == 'Canceled') return '40';
            else if (status == 'Closed') return '45';
            else if (status == 'Completed') return '50';
            else if (status == 'On Hold') return '35';
            else if (status == 'Pending') return '28';
            else if (status == 'Request/Enquiry') return '10';
            else if (status == 'Active') return '30';
            else return '30';
        }
        
    }
}