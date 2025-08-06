@RestResource(urlMapping='/api/csis/getorderwithitems/*')
global with sharing class CSISGetOrderAPI {
    
    @HttpGet
    global static void getOrderWithItems() {
        RestRequest req = RestContext.request;
        RestResponse res = RestContext.response;
        
        String requestURI = req.requestURI;
        String[] urlParts = requestURI.split('/');
        String orderNumber = urlParts[urlParts.size() - 1];
        
        String paddedOrderNumber = orderNumber.leftPad(6, '0');
        String fullOrderName = 'IN-' + paddedOrderNumber;
        
        try {
            if (String.isBlank(orderNumber)) {
                res.statusCode = 400;
                res.responseBody = Blob.valueOf('{"success":false,"message":"Order number is required"}');
                return;
            }
            
            
            List<bt_stripe__Sales_Document__c> docs = [
                SELECT Id, Name, bt_stripe__Total_Amount__c, bt_stripe__Balance_Paid_Amount__c,
                       bt_stripe__Balance_Due_Amount__c, bt_stripe__Tax_Amount__c, 
                       bt_stripe__Status__c, bt_stripe__Payment_Status__c,
                       CreatedDate, LastModifiedDate,
                       bt_stripe__Bill_To__r.Computed_ID__c,
                       conference360__Event__r.Event_ID__c,
                       conference360__Event__r.L3__c,
                       conference360__Event__r.conference360__Organizer_Account__r.Computed_ID__c
                FROM bt_stripe__Sales_Document__c 
                WHERE Name = :fullOrderName
                LIMIT 1
            ];
            
            if (docs.isEmpty()) {
                res.statusCode = 404;
                res.responseBody = Blob.valueOf('{"success":false,"message":"Order not found: ' + orderNumber + '"}');
                return;
            }
            
            bt_stripe__Sales_Document__c doc = docs[0];
            
            
            List<bt_stripe__Line_Item__c> lineItems = [
                SELECT Id, Line_Item_Status__c, bt_stripe__Product__r.Name, 
                       bt_stripe__Quantity__c, bt_stripe__Unit_Price__c,
                       bt_stripe__Total_Amount__c, bt_stripe__Description__c,
                       bt_stripe__Item_Name__c, bt_stripe__List_Price__c,
                       bt_stripe__Tax_Amount__c, bt_stripe__Sort_Order__c,
                       CreatedDate, LastModifiedDate,
                       conference360__Attendee__r.Computed_ID__c,
                       conference360__Attendee__r.conference360__Account__r.Computed_ID__c,
                       conference360__Attendee__r.conference360__First_Name2__c,
                       conference360__Attendee__r.conference360__Last_Name2__c,
                       conference360__Attendee__r.conference360__Title__c,
                       conference360__Attendee__r.conference360__Account__r.Name,
                       conference360__Attendee__r.conference360__Street__c,
                       conference360__Attendee__r.conference360__City__c,
                       conference360__Attendee__r.conference360__State__c,
                       conference360__Attendee__r.conference360__Postal_Code__c,
                       conference360__Attendee__r.conference360__Country__c,
                       conference360__Attendee__r.conference360__Email2__c,
                       conference360__Attendee__r.conference360__Phone2__c,
                       conference360__Attendee__r.conference360__Contact__r.Fax,
                       conference360__Attendee__r.conference360__Registration_Status__c,
                       conference360__Attendee__r.conference360__Event__r.Event_ID__c,
                       conference360__Attendee__r.conference360__Event__r.L3__c,
                       conference360__Event_Item__r.conference360__Product__r.ProductCode,
                       conference360__Event_Item__r.conference360__Product__r.Product_Code_Base__c,
                       bt_stripe__Sales_Document__r.Name
                FROM bt_stripe__Line_Item__c
                WHERE bt_stripe__Sales_Document__r.Name = :fullOrderName
            ];
            
            
            Map<String, Object> responseData = buildResponseData(doc, lineItems);
            Map<String, Object> fullResponse = new Map<String, Object>();
            fullResponse.put('success', true);
            fullResponse.put('message', 'Order retrieved successfully');
            fullResponse.put('data', responseData);
            
            res.statusCode = 200;
            res.responseBody = Blob.valueOf(JSON.serialize(fullResponse));
            
        } catch (QueryException ex) {
            res.statusCode = 404;
            res.responseBody = Blob.valueOf('{"success":false,"message":"Order not found: ' + orderNumber + '"}');
        } catch (Exception ex) {
            res.statusCode = 500;
            res.responseBody = Blob.valueOf('{"success":false,"message":"Error retrieving order: ' + ex.getMessage().replace('"', '\\"') + '"}');
        }
    }
    
    private static Map<String, Object> buildResponseData(bt_stripe__Sales_Document__c doc, List<bt_stripe__Line_Item__c> lineItems) {
        Map<String, Object> data = new Map<String, Object>();
        
        
        Map<String, Object> orderData = new Map<String, Object>();
        
        String[] numbers = doc.Name.split('-');
        orderData.put('OrderID', numbers[1]);
        
        
        if (doc.bt_stripe__Bill_To__r != null && String.isNotBlank(doc.bt_stripe__Bill_To__r.Computed_ID__c)) {
            orderData.put('OrderAccount', doc.bt_stripe__Bill_To__r.Computed_ID__c);
        } else if (doc.conference360__Event__r != null && 
                   doc.conference360__Event__r.conference360__Organizer_Account__r != null &&
                   String.isNotBlank(doc.conference360__Event__r.conference360__Organizer_Account__r.Computed_ID__c)) {
            orderData.put('OrderAccount', doc.conference360__Event__r.conference360__Organizer_Account__r.Computed_ID__c);
        } else {
            orderData.put('OrderAccount', '');
        }
        
        String orderStatus = 'A';
        if (!lineItems.isEmpty()) {
            String itemStatus = lineItems[0].Line_Item_Status__c;
            if (itemStatus == 'Canceled') {
                orderStatus = 'X';
            }
        }
        orderData.put('OrderStatus', orderStatus);
        
        orderData.put('OrderType', 'ER');
        orderData.put('EventID', doc.conference360__Event__r != null ? doc.conference360__Event__r.Event_ID__c : null);
        orderData.put('OrderTotal', doc.bt_stripe__Total_Amount__c != null ? doc.bt_stripe__Total_Amount__c : 0);
        orderData.put('OrderPayments', doc.bt_stripe__Balance_Paid_Amount__c != null ? doc.bt_stripe__Balance_Paid_Amount__c : 0);
        orderData.put('OrderDate', doc.createdDate != null ? doc.createdDate.format('yyyy-MM-dd\'T\'HH:mm:ss') : null);
        orderData.put('NetDue', doc.bt_stripe__Balance_Due_Amount__c != null ? doc.bt_stripe__Balance_Due_Amount__c : 0);
        orderData.put('Entered', doc.createdDate != null ? doc.createdDate.format('yyyy-MM-dd\'T\'HH:mm:ss') : null);
        orderData.put('Updated', doc.LastModifiedDate != null ? doc.LastModifiedDate.format('yyyy-MM-dd\'T\'HH:mm:ss') : null);
        orderData.put('OrderTax', doc.bt_stripe__Tax_Amount__c != null ? doc.bt_stripe__Tax_Amount__c : 0);
        orderData.put('L3', doc.conference360__Event__r != null && doc.conference360__Event__r.L3__c ? 'YES' : 'NO');
        orderData.put('InvoiceStatus', doc.bt_stripe__Status__c);
        orderData.put('PaymentStatus', doc.bt_stripe__Payment_Status__c);
        
        List<Map<String, Object>> orderItems = new List<Map<String, Object>>();
        for (bt_stripe__Line_Item__c lineItem : lineItems) {
            Map<String, Object> orderItem = new Map<String, Object>();
            
            String[] docNumbers = lineItem.bt_stripe__Sales_Document__r.Name.split('-');
            orderItem.put('OrderID', docNumbers[1]);
            orderItem.put('OrderLine', lineItem.bt_stripe__Sort_Order__c != null ? Integer.valueOf(lineItem.bt_stripe__Sort_Order__c) : 1);
            orderItem.put('RegistrationAccount', lineItem.conference360__Attendee__r != null && 
                         lineItem.conference360__Attendee__r.conference360__Account__r != null ? 
                         lineItem.conference360__Attendee__r.conference360__Account__r.Computed_ID__c : '');
            orderItem.put('RegType', null);
            orderItem.put('ResourceCode', lineItem.conference360__Event_Item__r != null && 
                         lineItem.conference360__Event_Item__r.conference360__Product__r != null ? 
                         lineItem.conference360__Event_Item__r.conference360__Product__r.ProductCode : null);
            orderItem.put('ResourceType', lineItem.conference360__Event_Item__r != null && 
                         lineItem.conference360__Event_Item__r.conference360__Product__r != null ? 
                         lineItem.conference360__Event_Item__r.conference360__Product__r.Product_Code_Base__c : null);
            orderItem.put('ItemDescription', lineItem.bt_stripe__Item_Name__c);
            orderItem.put('ItemStatus', lineItem.Line_Item_Status__c == 'Active' ? 'O' : 'X');
            orderItem.put('Quantity', lineItem.bt_stripe__Quantity__c != null ? lineItem.bt_stripe__Quantity__c : 1);
            orderItem.put('UnitCharge', lineItem.bt_stripe__List_Price__c != null ? lineItem.bt_stripe__List_Price__c : 0);
            orderItem.put('ItemTax', lineItem.bt_stripe__Tax_Amount__c != null ? lineItem.bt_stripe__Tax_Amount__c : 0);
            orderItem.put('Entered', lineItem.CreatedDate != null ? lineItem.CreatedDate.format('yyyy-MM-dd\'T\'HH:mm:ss') : null);
            orderItem.put('Updated', lineItem.LastModifiedDate != null ? lineItem.LastModifiedDate.format('yyyy-MM-dd\'T\'HH:mm:ss') : null);
            
            orderItems.add(orderItem);
        }
        orderData.put('OrderItems', orderItems);
        
        List<Map<String, Object>> registrants = new List<Map<String, Object>>();
        Set<Id> processedAttendees = new Set<Id>();
        
        for (bt_stripe__Line_Item__c lineItem : lineItems) {
            if (lineItem.conference360__Attendee__r != null && !processedAttendees.contains(lineItem.conference360__Attendee__r.Id)) {
                processedAttendees.add(lineItem.conference360__Attendee__r.Id);
                
                Map<String, Object> registrant = new Map<String, Object>();
                
                registrant.put('RegAccountCode', lineItem.conference360__Attendee__r.conference360__Account__r != null ? 
                              lineItem.conference360__Attendee__r.conference360__Account__r.Computed_ID__c : '');
                registrant.put('ExternalCode', lineItem.conference360__Attendee__r.conference360__Account__r != null ? 
                              lineItem.conference360__Attendee__r.conference360__Account__r.Computed_ID__c : '');
                registrant.put('FirstName', lineItem.conference360__Attendee__r.conference360__First_Name2__c);
                registrant.put('LastName', lineItem.conference360__Attendee__r.conference360__Last_Name2__c);
                registrant.put('Title', lineItem.conference360__Attendee__r.conference360__Title__c);
                registrant.put('CompanyName', lineItem.conference360__Attendee__r.conference360__Account__r != null ? 
                              lineItem.conference360__Attendee__r.conference360__Account__r.Name : '');
                registrant.put('AddressLine1', lineItem.conference360__Attendee__r.conference360__Street__c);
                registrant.put('City', lineItem.conference360__Attendee__r.conference360__City__c);
                registrant.put('StateCode', lineItem.conference360__Attendee__r.conference360__State__c);
                registrant.put('PostalCode', lineItem.conference360__Attendee__r.conference360__Postal_Code__c);
                registrant.put('CountryCode', lineItem.conference360__Attendee__r.conference360__Country__c);
                registrant.put('EmailAddress', lineItem.conference360__Attendee__r.conference360__Email2__c);
                registrant.put('MainPhone', lineItem.conference360__Attendee__r.conference360__Phone2__c);
                registrant.put('MainFax', lineItem.conference360__Attendee__r.conference360__Contact__r != null ? 
                              lineItem.conference360__Attendee__r.conference360__Contact__r.Fax : null);
                registrant.put('RegSeq', lineItem.conference360__Attendee__r.Computed_ID__c);
                registrant.put('EventId', lineItem.conference360__Attendee__r.conference360__Event__r != null ? 
                              lineItem.conference360__Attendee__r.conference360__Event__r.Event_ID__c : null);
                registrant.put('Credentials', null);
                registrant.put('L3', lineItem.conference360__Attendee__r.conference360__Event__r != null && 
                              lineItem.conference360__Attendee__r.conference360__Event__r.L3__c ? 'YES' : 'NO');
                registrant.put('RegistrationStatus', lineItem.conference360__Attendee__r.conference360__Registration_Status__c == 'Registered' ? 'A' : 'X');
                
                registrants.add(registrant);
            }
        }
        
        data.put('orderData', orderData);
        data.put('registrants', registrants);
        
        return data;
    }
}