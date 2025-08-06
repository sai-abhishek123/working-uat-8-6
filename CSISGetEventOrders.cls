@RestResource(urlMapping='/api/csis/geteventorders/*')
global with sharing class CSISGetEventOrders {
    
    @HttpGet
    global static EventInvoicesResponse getInvoicesByEventId() {
        RestRequest req = RestContext.request;
        RestResponse res = RestContext.response;
        
        String requestURI = req.requestURI;
        String eventId = requestURI.substring(requestURI.lastIndexOf('/') + 1);
        
        EventInvoicesResponse response = new EventInvoicesResponse();
        
        try {
            if (String.isBlank(eventId)) {
                response.success = false;
                response.message = 'EventID is required';
                res.statusCode = 400;
                return response;
            }
            
            List<conference360__Event__c> events = [SELECT Id, Event_ID__c, Name FROM conference360__Event__c WHERE Event_ID__c = :eventId LIMIT 1];
            
            if (events.isEmpty()) {
                response.success = false;
                response.message = 'Event not found with EventID: ' + eventId;
                res.statusCode = 404;
                return response;
            }
            
            conference360__Event__c event = events[0];
            
            List<bt_stripe__Sales_Document__c> invoices = [SELECT Id, Name FROM bt_stripe__Sales_Document__c WHERE conference360__Event__c = :event.Id ORDER BY CreatedDate DESC];
            
            List<String> invoiceNumbers = new List<String>();
            
            for (bt_stripe__Sales_Document__c invoice : invoices) {
                if (String.isNotBlank(invoice.Name) && invoice.Name.contains('-')) {
                    String numberPart = invoice.Name.substring(invoice.Name.indexOf('-') + 1);
                    invoiceNumbers.add(numberPart);
                }
            }
            
            response.success = true;
            response.message = 'Invoice numbers retrieved successfully';
            response.eventId = eventId;
            response.eventName = event.Name;
            response.invoiceCount = invoiceNumbers.size();
            response.invoiceNumbers = invoiceNumbers;
            res.statusCode = 200;
            
        } catch (Exception ex) {
            response.success = false;
            response.message = 'Error retrieving invoices: ' + ex.getMessage();
            res.statusCode = 500;
        }
        
        return response;
    }
    
    global class EventInvoicesResponse {
        public Boolean success { get; set; }
        public String message { get; set; }
        public String eventId { get; set; }
        public String eventName { get; set; }
        public Integer invoiceCount { get; set; }
        public List<String> invoiceNumbers { get; set; }
        
        public EventInvoicesResponse() {
            this.success = false;
            this.message = '';
            this.eventId = '';
            this.eventName = '';
            this.invoiceCount = 0;
            this.invoiceNumbers = new List<String>();
        }
    }
}