Class Fitbit.Util.Test Extends %RegisteredObject
{

/// Test HS.FHIRServer.RestClient.Interop
ClassMethod Test()
{
    #dim client as HS.FHIRServer.RestClient.Interop = ##class(HS.FHIRServer.RestClient.Interop).CreateInstance(,,,,,,,)

    do client.SetResponseFormat("JSON")

    	set patient = {
		"resourceType": "Patient",
		"identifier": [
			{
				"system": "xyz",
				"value": "123"
			}
		],
		"active": true
    }

    #dim response as HS.FHIRServer.API.Data.RestClient.Response = client.ConditionalUpdate("Patient", patient, "identifier=primaryidentifierSystem|primaryIdentifierValue")

    w response.Status
}

}
