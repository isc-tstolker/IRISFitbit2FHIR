Include (%occErrors, Ensemble)

/// GetUserData. This is called after adding a new user, but can also be called at a later moment in time to re-synchronize
Class Fitbit.BP.GetUserData Extends Fitbit.BP.FHIRBase [ ClassType = persistent ]
{

/// Where to send the API requests
Property GoogleHealthAPI As Ens.DataType.ConfigName [ InitialExpression = "GoogleHealthAPI" ];

Parameter SETTINGS = "GoogleHealthAPI:Basic";

/// GetUserData
Method OnRequest(pRequest As Fitbit.Api.Client.requests.GenericRequest, Output pResponse As Ens.Response) As %Status
{
	#dim sc As %Status = $$$OK
	#dim profile As Fitbit.Api.Client.model.Profile

	try
	{
		set isSyncForNotification = pRequest.%IsA("Fitbit.Msg.NotificationRequest")
		set scopes = ##class(Fitbit.DB.UserTokens).GetScopesForUser(pRequest.UserId, .startDate)
		set identity = ""

		if (scopes [ "profile") && 'isSyncForNotification
		{
			set accessToken = ##class(Fitbit.DB.UserTokens).GetTokenForUser(pRequest.UserId)

			if (accessToken = "")
			{
				return $$$ERROR($$$GeneralError, "User " _ pRequest.UserId _ " has not been authorized yet")
			}

			set profile = ..GetProfile(pRequest.UserId) // Get User profile
			set profile.MemberSince = $ZDATE($ZDATEH(profile.membershipStartDate.year _ "-" _ profile.membershipStartDate.month _ "-" _ profile.membershipStartDate.day, 3), 3)

			set identity = ..GetIdentity(pRequest.UserId)

			/// {
			///   "name": "users/me/identity",
			///   "legacyUserId": "4D8CR2",
			///   "healthUserId": "7956251254760918743"
			/// }
			set patientId = ..CreateOrUpdatePatient(accessToken, identity)
			set identity.patientId = patientId
		}
		else // Assume defaults
		{
			set profile = {
				"MemberSince": ($ZDATE(-366 + $H, 3)) // Get data for one year
			}
		}

		if (scopes [ "settings")
		{
			set devices = ..GetDevices(pRequest.UserId)

			if $ISOBJECT(devices.pairedDevices)
			{
				for index = 1:1:devices.pairedDevices.%Size()
				{
					do ..SaveDevice(patientId, devices.pairedDevices.%Get(index - 1))
				}
			}
		}

		if (startDate = "") || (startDate = $CHAR(0))
		{
			set startDate = profile.MemberSince
		}

		set newstartDate = $ZDATETIME($HOROLOG, 3, 5)

		if (scopes [ "activity")
		{
			do ..SyncActivity(pRequest.UserId, patientId, startDate, "steps")
			do ..SyncActivity(pRequest.UserId, patientId, startDate, "total-calories")
			do ..SyncDailyRestingHeartRate(pRequest.UserId, patientId, startDate)
		}

		if (scopes [ "health") && 'isSyncForNotification
		{
			// Get length and pass to sync weight for BMI calculations
			set heightDataPoint = ..GetLastGoogleHealthDataPoint(pRequest.UserId, "height")
			set height = ""
			
			if $ISOBJECT(heightDataPoint)
			{
				set height = heightDataPoint.height.heightMillimeters / 1000.0
				do ..CreateOrUpdateHeightObservation(patientId, heightDataPoint)
			}

			do ..SyncWeight(pRequest.UserId, patientId, height, startDate)
		}

		do ##class(Fitbit.DB.UserTokens).UpdateIdentityAndLastSynchronized(pRequest.UserId, newstartDate, identity)
	}
	catch ex
	{
		set sc = ex.AsStatus()

		$$$LOGERROR("Fout tijdens uitvoeren van " _ $CLASSNAME() _ ": " _ $System.Status.GetErrorText(sc))
	}

	return sc
}

/// Save the Fitbit profile as FHIR Patient
Method CreateOrUpdatePatient(profile As Fitbit.DB.UserTokens, identity As %DynamicObject) as %String
{
	// First get FHIR Patient with the specified ID
	set patient = ""

	if (identity.legacyUserId '= "")
	{
		set patientId = identity.legacyUserId
		set patient = ..GetFHIRResource("Patient", identity.legacyUserId)
	}
	else
	{
		set patientId = profile.UserId
	}

	if (patient = "") || (patient.resourceType '= "Patient") // Not found
	{
		set patient = {
			"resourceType": "Patient",
			"id": (patientId),
			"identifier": [
			],
			"active": true,
			"name": [
				{
					"use": "official",
					"text": (profile.name),
					"family": (profile.family),
					"given": [ (profile.given) ]
				}
			]
		}
	}

	do ..SetIdentifier(patient, ..#FitbitIdentifierSystem, identity.legacyUserId)
	do ..SetIdentifier(patient, ..#HealthIdentifierSystem, identity.healthUserId)

	if (..SendFHIRResource("PUT", patient, "Patient/" _ patientId) = "")
	{
		$$$ThrowOnError($$$ERROR($$$GeneralError, "Failed to save Fitbit User '" _ profile.UserId _ "' as Patient in the FHIR Store"))
	}

	return patientId
}

/// Set the given identifier to the specified value
ClassMethod SetIdentifier(resource As %DynamicObject, system As %String, value as %String)
{
	if value = ""
	{
		return
	}

	for index = 1:1:resource.identifier.%Size()
	{
		set identifier = resource.identifier.%Get(index - 1)

		if identifier.system = system
		{
			set identifier.value = value
			return
		}
	}

	// Not found, add!
	do resource.identifier.%Push({
		"system": (system),
		"value": (value)
	})
}

/// Get the users profile
Method GetProfile(googleId as %String) As %DynamicObject
{
	set request = ##class(Fitbit.Api.Client.requests.getProfile).%New()
	set request.UserId = googleId

	$$$ThrowOnError(..SendRequestSync(..GoogleHealthAPI, request, .response))

	#dim response as Fitbit.Api.Client.responses.getProfile

	return {}.%FromJSON(response.body)
}

/// Get the users identity, this returns the original Fitbit User Id
Method GetIdentity(googleId as %String) As %DynamicObject
{
	set request = ##class(Fitbit.Api.Client.requests.getIdentity).%New()
	set request.UserId = googleId

	$$$ThrowOnError(..SendRequestSync(..GoogleHealthAPI, request, .response))

	#dim response as Fitbit.Api.Client.responses.getIdentity

	return {}.%FromJSON(response.body)
}

/// Sync historic Activity Observations
Method SyncActivity(googleId As %String, patientId As %String, startDate As %String, dataType As %String)
{
	set endDate = $ZDATE(+$HOROLOG, 3)
	set pageToken = ""

	for
	{
		set dataPoints = ..GetGoogleHealthDailyRollUp(googleId, dataType, startDate, endDate, , .pageToken)

		if '$ISOBJECT(dataPoints)
		{
			return
		}

		for index = 1:1:dataPoints.%Size()
		{
			set dataPoint = dataPoints.%Get(index - 1)

			if (dataType = "steps")
			{
				set value = dataPoint.steps.countSum
				set activity = "Steps"
			}
			elseif (dataType = "total-calories")
			{
				set value = dataPoint.totalCalories.kcalSum
				set activity = "Calories"
			}

			do ..SaveActivityObservation(patientId, activity, ..CivilToDateTime(dataPoint.civilStartTime), ..CivilToDateTime(dataPoint.civilEndTime, 1), +value)
		}

		if pageToken = ""
		{
			return
		}
	}
}

/// Return a civil date Time to a String
ClassMethod CivilToDateTimeTest()
{
	write !,"start:",..CivilToDateTime({
        "date": {
          "year": 2026,
          "month": 12,
          "day": 26
        },
        "time": {}
      }),!

	write "end:", ..CivilToDateTime({
        "date": {
          "year": 2026,
          "month": 12,
          "day": 27
        },
        "time": {}
      }, 1),!,!
}

/// Return a civil date Time to a String
ClassMethod CivilToDateTime(civil As %DynamicObject, isEnd As %Boolean = 0) As %String
{
	set date = civil.date.year _ "-" _ civil.date.month _ "-" _ civil.date.day

	if $ISOBJECT(civil.time) && (civil.time.%Size() > 0)
	{
		set dateTime = date _ " "_ civil.time.hours _ ":" _ civil.time.minutes _ ":" _ civil.time.seconds _ "." _ civil.time.nanos
	}
	else
	{
		set dateTime = date _ " 00:00:00.000000000"
	}

	if isEnd // subtract 1 nanosecond
	{
		&sql(SELECT DATEADD(ns, -1, :dateTime) into :dateTime)
	}
	else
	{
		&sql(SELECT DATEADD(ns, 0, :dateTime) into :dateTime)
	}

	return $REPLACE(dateTime, " ", "T") _ "Z"
}

/// Return a civil date to a String
ClassMethod CivilToDate(civil As %DynamicObject) As %String
{
	return civil.date.year _ "-" _ civil.date.month _ "-" _ civil.date.day
}

/// Sync Dailyrestingheartrate using Google Health API
Method SyncDailyRestingHeartRate(googleId as %String, patientId As %String, startDate As %String)
{
	set startday = $ZDATEH(startDate, 3)
	set pageToken = ""

	for
	{
		set dataPoints = ..GetGoogleHealthDataPoints(googleId, "daily-resting-heart-rate", .pageToken, 1)

		if $ISOBJECT(dataPoints)
		{
			for index = 1:1:dataPoints.%Size()
			{
				set dataPoint = dataPoints.%Get(index - 1).dailyRestingHeartRate

				if $ZDATEH(..CivilToDate(dataPoint), 3) < startday
				{
					// we have processed all data
					return
				}

				do ..SaveActivityObservation(patientId, "Heartrateresting", ..CivilToDateTime(dataPoint), ..CivilToDateTime(dataPoint, 1), +dataPoint.beatsPerMinute)
			}
		}

		if pageToken = ""
		{
			return
		}
	}
}

/// Sync Weight Observations using Google Health API
Method SyncWeight(googleId as %String, patientId As %String, height as %Numeric, startDate As %String)
{
	set startday = $ZDATEH(startDate, 3)
	set pageToken = ""

	for
	{
		set dataPoints = ..GetGoogleHealthDataPoints(googleId, "weight", .pageToken)

		if $ISOBJECT(dataPoints)
		{
			for index = 1:1:dataPoints.%Size()
			{
				set dataPoint = dataPoints.%Get(index - 1)

				if $ZDATEH(dataPoint.weight.sampleTime.physicalTime, 3) < startday
				{
					// we have processed all data
					return
				}

				// Get matching Fat percentage
				set fatDataPoint = ..GetGoogleHealthDataPointById(googleId, "body-fat", $PIECE(dataPoint.name, "/", *))

				do ..SaveWeightObservation(patientId, dataPoint, height, fatDataPoint.bodyFat.percentage)
			}
		}

		if pageToken = ""
		{
			return
		}
	}
}

/// Calculate the BMI
ClassMethod CalculateBMI(weight As %Numeric, height As %Numeric) As %Numeric
{
    if (height <= 0) || (weight <= 0)
    {
        return ""
    }

    return +$FNUMBER(weight / (height * height), "", 2)
}

/// Get a daily rollup for a day
Method GetGoogleHealthDailyRollUp(googleId As %String, dataType As %String, startDate As %String, endDate As %String, windowSizeDays As %Integer = "", ByRef pageToken as %String) As %DynamicObject
{
	set request = ##class(Fitbit.Api.Client.requests.getDailyRollUp).%New()
	set request.UserId = googleId
	set request.pathDataType = dataType
	set request.startDate = startDate
	set request.endDate = endDate
	set request.windowSizeDays = windowSizeDays
	set request.pageToken = pageToken

	$$$ThrowOnError(..SendRequestSync(..GoogleHealthAPI, request, .response))

	#dim response as Fitbit.Api.Client.responses.GenericResponse

	set json = ##class(%DynamicAbstractObject).%FromJSON(response.body)
	set pageToken = json.nextPageToken

	return json.rollupDataPoints
}

/// Get a page with dataPoints
/// See https://developers.google.com/health/reference/rest/v4/users.dataTypes.dataPoints#DataPoint.FIELDS.name for possible values
Method GetGoogleHealthDataPoints(googleId As %String, dataType As %String, ByRef pageToken as %String, doReconcile as %Boolean = 0) As %DynamicObject
{
	set request = ##class(Fitbit.Api.Client.requests.getDataPoints).%New()
	set request.UserId = googleId
	set request.pathDataType = dataType
	set request.pageToken = pageToken
	set request.doReconcile = doReconcile

	$$$ThrowOnError(..SendRequestSync(..GoogleHealthAPI, request, .response))

	#dim response as Fitbit.Api.Client.responses.getDataPoints

	set json = ##class(%DynamicAbstractObject).%FromJSON(response.body)
	set pageToken = json.nextPageToken

	return json.dataPoints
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

/// Get active devices and Save to FHIR
Method GetDevices(googleId As %String) As %DynamicObject
{
	set request = ##class(Fitbit.Api.Client.requests.getDevices).%New()
	set request.UserId = googleId

	$$$ThrowOnError(..SendRequestSync(..GoogleHealthAPI, request, .response))
	#dim response As Fitbit.Api.Client.responses.getDevices

	return ##class(%DynamicAbstractObject).%FromJSON(response.body)
}

Storage Default
{
<Data name="GetUserDataDefaultData">
<Subscript>"GetUserData"</Subscript>
<Value name="1">
<Value>GoogleHealthAPI</Value>
</Value>
</Data>
<DefaultData>GetUserDataDefaultData</DefaultData>
<Type>%Storage.Persistent</Type>
}

}
