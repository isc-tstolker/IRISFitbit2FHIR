Include (%occErrors, Ensemble)

/// GetUserData. This is called after adding a new user, but can also be called at a later moment in time to re-synchronize
Class Fitbit.BP.GetUserData Extends Fitbit.BP.FHIRBase [ ClassType = persistent ]
{

Parameter SETTINGS = "FitbitWebAPI:Basic,FHIRInterop:Basic";

/// Where to send the API requests
Property FitbitWebAPI As Ens.DataType.ConfigName [ InitialExpression = "FitbitWebAPI" ];

/// GetUserData
Method OnRequest(pRequest As Fitbit.Api.Client.requests.GenericRequest, Output pResponse As Ens.Response) As %Status
{
	#dim sc As %Status = $$$OK
	#dim profile As Fitbit.Api.Client.model.Profile

	try
	{
		set scopes = ##class(Fitbit.DB.UserTokens).GetScopesForUser(pRequest.UserId, .startdate)

		if scopes [ "profile"
		{
			set accessToken = ##class(Fitbit.DB.UserTokens).GetTokenForUser(pRequest.UserId)

			if (accessToken = "")
			{
				return $$$ERROR($$$GeneralError, "User " _ pRequest.UserId _ " has not been authorized yet")
			}

			set profile = ..GetProfile() // Get User profile
			set profile.Timezone = "Europe/Amsterdam"
			set profile.MemberSince = $ZDATE($ZDATEH(profile.membershipStartDate.year _ "-" _ profile.membershipStartDate.month _ "-" _ profile.membershipStartDate.day, 3), 3)
			#; $$$ThrowOnError(##class(Fitbit.DB.UserTokens).UpdateTimezone(pRequest.UserId, profile.Timezone))

			set identity = ..GetIdentity()

			/// {
			///   "name": "users/me/identity",
			///   "legacyUserId": "4D8CR2",
			///   "healthUserId": "7956251254760918743"
			/// }
			set patientId = ..CreateOrUpdatePatient(accessToken, identity)
			#; do ..CreateOrUpdateHeightObservation(pRequest.UserId, profile.Timezone, profile.Height)
		}
		else // Assume defaults
		{
			set profile = {
				"Timezone": "Europe/Amsterdam",
				"MemberSince": ($ZDATE(-366 + $H, 3)) // Get data for one year
			}
		}

		#; if scopes [ "settings"
		#; {
		#; 	do ..GetAndSaveDevices(pRequest.UserId, profile.Timezone)
		#; }

		if (startdate = "") || (startdate = $CHAR(0))
		{
			set startdate = profile.MemberSince
		}

		set newstartDate = $ZDATETIME($HOROLOG, 3, 5)

		#; if scopes [ "activity"
		#; {
		#; 	do ..SyncActivity(pRequest.UserId, profile.Timezone, startdate)
		#; }

		if scopes [ "health"
		{
			// TBD: Add dynamic start date
			do ..SyncWeight(patientId, profile.Timezone, "2026-12-18")
		}

		do ##class(Fitbit.DB.UserTokens).UpdateLastSynchronized(pRequest.UserId, newstartDate)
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
Method GetProfile() As %DynamicObject
{
	set request = ##class(Fitbit.Api.Client.requests.getProfile).%New()

	$$$ThrowOnError(..SendRequestSync(..FitbitWebAPI, request, .response))

	#dim response as Fitbit.Api.Client.responses.getProfile

	return {}.%FromJSON(response.body)
}

/// Get the users identity, this returns the original Fitbit User Id
Method GetIdentity() As %DynamicObject
{
	set request = ##class(Fitbit.Api.Client.requests.getIdentity).%New()

	$$$ThrowOnError(..SendRequestSync(..FitbitWebAPI, request, .response))

	#dim response as Fitbit.Api.Client.responses.getIdentity

	return {}.%FromJSON(response.body)
}

/// Sync historic Activity Observations
/// This can best be done by retrieving Get Activity Time Series by Date Range for steps and calories
Method SyncActivity(googleId As %String, timezone As %String, startdate As %String)
{
	set max = 1094 // maximum number of days is 1095
	set startday = $ZDATEH(startdate, 3)
	set yesterday = -1 + $HOROLOG

	for day = startday:(max + 1):yesterday
	{
		set request = ##class(Fitbit.Api.Client.requests.getActivitiesResourceByDateRange).%New()
		set request.UserId = googleId
		set request.pathbasedate = $ZDATE(day, 3)

		if (day + max) > yesterday
		{
			set request.pathenddate = $ZDATE(yesterday, 3)
		}
		else
		{
			set request.pathenddate = $ZDATE(day + max, 3)
		}

		do ..SyncActivityRange(request, timezone, "steps")
		do ..SyncActivityRange(request, timezone, "calories")
	}
}

/// Description
Method SyncActivityRange(request As Fitbit.Api.Client.requests.getActivitiesResourceByDateRange, timezone As %String, activity As %String)
{
	set request = request.%ConstructClone() // Avoid that all visual trace entries show "calories"
	set request.pathresourcepath = activity

	$$$ThrowOnError(..SendRequestSync(..FitbitWebAPI, request, .response))

	#dim response as Fitbit.Api.Client.responses.getActivitiesResourceByDateRange

	do ..SaveActivityObservationRange(request.UserId, timezone, response.ValueList, activity)
}

/// Sync Weight Observations using Google Health API
Method SyncWeight(patientId As %String, timezone As %String, startdate As %String)
{
	set startday = $ZDATEH(startdate, 3)
	set pageToken = ""

	for
	{
		set request = ##class(Fitbit.Api.Client.requests.getWeightDataPoints).%New()
		set request.pageToken = pageToken

		$$$ThrowOnError(..SendRequestSync(..FitbitWebAPI, request, .response))

		#dim response as Fitbit.Api.Client.responses.getWeightDataPoints

		set json = ##class(%DynamicAbstractObject).%FromJSON(response.body)
		set pageToken = json.nextPageToken

		if $ISOBJECT(json.dataPoints)
		{
			for index = 1:1:json.dataPoints.%Size()
			{
				set dataPoint = json.dataPoints.%Get(index - 1)

				if $ZDATEH(dataPoint.weight.sampleTime.physicalTime, 3) < startday
				{
					// we have processed all data
					return
				}

				do ..SaveWeightDataPoint(patientId, dataPoint, startday)
			}
		}

		if pageToken = ""
		{
			return
		}
	}
}

/// Get active devices and Save to FHIR
Method GetAndSaveDevices(googleId As %String, timezone As %String)
{
	set request = ##class(Fitbit.Api.Client.requests.getDevices).%New()
	set request.UserId = googleId

	$$$ThrowOnError(..SendRequestSync(..FitbitWebAPI, request, .response))
	#dim response As Fitbit.Api.Client.responses.getDevices

	for index = 1:1:response.Devices.Count()
	{
		#dim device as Fitbit.Api.Client.model.Device = response.Devices.GetAt(index)

		/// Save Device
		do ..SaveDevice(googleId, timezone, device)
	}
}

Storage Default
{
<Data name="GetUserDataDefaultData">
<Subscript>"GetUserData"</Subscript>
<Value name="1">
<Value>FitbitWebAPI</Value>
</Value>
</Data>
<DefaultData>GetUserDataDefaultData</DefaultData>
<Type>%Storage.Persistent</Type>
}

}
