Include Ensemble

/// HandleNotification is called by the REST API for notifications received from Fitbit
Class Fitbit.BP.HandleNotification Extends Fitbit.BP.FHIRBase [ ClassType = persistent ]
{

/// Where to send the API requests
Property GoogleHealthAPI As Ens.DataType.ConfigName [ InitialExpression = "GoogleHealthAPI" ];

/// Make empty when you do not want to start the initial download.
Property GetUserData As Ens.DataType.ConfigName [ InitialExpression = "GetUserData" ];

Parameter SETTINGS = "GetUserData:Basic,GoogleHealthAPI:Basic";

/// HandleNotification is called Async
Method OnRequest(pRequest As Fitbit.Msg.NotificationRequest, Output pResponse As Ens.Response) As %Status
{
	#dim sc As %Status = $$$OK

	try
	{
		set notifications = [].%FromJSON(pRequest.Payload)
		set handledSteps = 0

		for index = 1:1:notifications.%Size()
		{
			set notification = notifications.%Get(index - 1)

			if '$ISOBJECT(notification.data)
			{
				$$$TRACE("Found unexpected notification without data element")
				continue
			}
	
			set data = notification.data
			set userId = ##class(Fitbit.DB.UserTokens).GetUserIdForHealthUser(data.healthUserId, .patientId)

			if data.dataType = "weight"
			{
				if data.operation = "UPSERT"
				{
					do ..GetAndSaveWeightObservations(userId, patientId, data.recordId)
 					continue
				}

				if data.operation = "DELETE"
				{
					do ..DeleteFHIRResource("Observation/" _ patientId _ "." _ data.recordId)
					continue
				}


				$$$TRACE("Operation type " _ data.operation _ " has not been implemented for weight")
				continue
			}
			
			if (data.dataType = "steps")
			{
				if (..GetUserData '= "") && ('handledSteps) // Only send steos once
				{
					$$$ThrowOnError(..SendRequestAsync(..GetUserData, pRequest, 0))
					set handledSteps = 1
				}
			}

			$$$LOGWARNING("DataType " _ data.dataType _ " is not yet not handled")
		}
	}
	catch ex
	{
		set sc = ex.AsStatus()

		$$$LOGERROR("Fout tijdens uitvoeren van " _ $CLASSNAME() _ ": " _ $System.Status.GetErrorText(sc))
	}

	return sc
}

/// Get weight for specified date
Method GetAndSaveWeightObservations(userId As %String, patientId As %String, recordId as %String)
{
	set heightDataPoint = ..GetLastGoogleHealthDataPoint(userId, "height")
	set height = ""
	
	if $ISOBJECT(heightDataPoint)
	{
		set height = heightDataPoint.height.heightMillimeters / 1000.0
		do ..CreateOrUpdateHeightObservation(patientId, heightDataPoint)
	}

	set weightDataPoint = ..GetGoogleHealthDataPointById(userId, "weight", recordId)
	set fatDataPoint = ..GetGoogleHealthDataPointById(userId, "body-fat", recordId)

	do ..SaveWeightObservation(patientId, weightDataPoint, height, fatDataPoint.bodyFat.percentage)
}

/// Get last dataPoint
Method GetLastGoogleHealthDataPoint(googleId As %String, dataType As %String) As %DynamicObject
{
	set request = ##class(Fitbit.Api.Client.requests.getDataPoints).%New()
	set request.UserId = googleId
	set request.pathDataType = dataType
	set request.pageSize = 1

	$$$ThrowOnError(..SendRequestSync(..GoogleHealthAPI, request, .response))

	#dim response as Fitbit.Api.Client.responses.getDataPoints

	return ##class(%DynamicAbstractObject).%FromJSON(response.body).dataPoints.%Get(0)
}

/// Get dataPoint by Id
Method GetGoogleHealthDataPointById(googleId As %String, dataType As %String, id as %String) As %DynamicObject
{
	set request = ##class(Fitbit.Api.Client.requests.getDataPoints).%New()
	set request.UserId = googleId
	set request.pathDataType = dataType
	set request.pathId = id

	$$$ThrowOnError(..SendRequestSync(..GoogleHealthAPI, request, .response))

	#dim response as Fitbit.Api.Client.responses.getDataPoints

	return ##class(%DynamicAbstractObject).%FromJSON(response.body)
}

/// Get Activity for specified date
Method GetActivityForDate(userId As %String, date As %String) As Fitbit.Api.Client.model.Activities
{
	set request = ##class(Fitbit.Api.Client.requests.getActivitiesByDate).%New()
	set request.UserId = userId
	set request.pathdate = date

	$$$ThrowOnError(..SendRequestSync(..GoogleHealthAPI, request, .response))

	#dim response as Fitbit.Api.Client.responses.getActivitiesByDate

	return response.Activities
}

Storage Default
{
<Data name="HandleNotificationDefaultData">
<Subscript>"HandleNotification"</Subscript>
<Value name="1">
<Value>GoogleHealthAPI</Value>
</Value>
<Value name="2">
<Value>GetUserData</Value>
</Value>
</Data>
<DefaultData>HandleNotificationDefaultData</DefaultData>
<Type>%Storage.Persistent</Type>
}

}
