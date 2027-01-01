Include Ensemble

/// Add or Update User after Authorization
/// This means:
/// - Add Subscriptions
/// - Perform initial download of data
/// - Start BP GetUserData when configured
Class Fitbit.BP.AddOrUpdateUser Extends Ens.BusinessProcess [ ClassType = persistent ]
{

Parameter GoogleSecret = "TV3oNnaumS9ETiP1MFbjIA3tqrnur8mr";

Parameter NotificationUrl = "https://iris.dev.iscdev.nl/fitbit/notify";

/// Google project number
Property GoogleProjectNumber As %String [ InitialExpression = "21595084277" ];

/// Make empty when you do not want to start the initial download.
Property GetUserData As Ens.DataType.ConfigName [ InitialExpression = "GetUserData" ];

/// Where to send the Google Health API requests
Property GoogleHealthAPI As Ens.DataType.ConfigName [ InitialExpression = "GoogleHealthAPI" ];

/// Where to send the remaining Google API requests
Property GoogleAPI As Ens.DataType.ConfigName [ InitialExpression = "GoogleAPI" ];

Parameter SETTINGS = "GoogleProjectNumber:Basic,GetUserData:Basic,GoogleHealthAPI:Basic,GoogleAPI:Basic";

/// AddOrUpdateUser is called Async
Method OnRequest(pRequest As Fitbit.Api.Client.requests.GenericRequest, Output pResponse As Ens.Response) As %Status
{
	#dim sc As %Status = $$$OK

	try
	{
		// Determine which subscriptions are allowed
		set scopes = ##class(Fitbit.DB.UserTokens).GetScopesForUser(pRequest.UserId)

		// Add subscribers, see https://developers.google.com/health/reference/rest/v4/projects.subscribers 

		// Determine if these subscribers already exist, otherwise add!
		#dim subscribers as %DynamicArray = ..ListSubscribers()
		set found = 0

		if $ISOBJECT(subscribers)
		{
			for index = 1:1:subscribers.%Size()
			{
				set subscriber = subscribers.%Get(index - 1)

				if subscriber.endpointUri = ..#NotificationUrl
				{
					$$$LOGINFO("There is already a subscriber for endpoint " _ ..#NotificationUrl)
					set found = 1
					quit
				}
			}
		}

		if 'found
		{
			$$$LOGWARNING("No subscriber found for endpoint " _ ..#NotificationUrl _ "; creating a new one")
			do ..CreateSubscriber()
		}


		if (..GetUserData '= "")
		{
			$$$ThrowOnError(..SendRequestAsync(..GetUserData, pRequest, 0))
		}
	}
	catch ex
	{
		set sc = ex.AsStatus()

		$$$LOGERROR("Fout tijdens uitvoeren van " _ $CLASSNAME() _ ": " _ $System.Status.GetErrorText(sc))
	}

	return sc
}

/// List subscribers
Method ListSubscribers() As %DynamicArray
{
	set request = ##class(Google.GetRequest).%New()
	set request.Path = "/projects/" _ ..GoogleProjectNumber _ "/subscribers"

	$$$ThrowOnError(..SendRequestSync(..GoogleAPI, request, .response))
	#dim response as Google.Response

	return {}.%FromJSON(response.EntityBody).subscribers
}

/// Create subscriber
Method CreateSubscriber() As %DynamicArray
{
	set request = ##class(Google.PostRequest).%New()
	set request.Path = "/projects/" _ ..GoogleProjectNumber _ "/subscribers"
	set payload = {
		"endpointUri": (..#NotificationUrl),
		"subscriberConfigs": [
			{
				"dataTypes": [
					"weight",
					"steps",
					"daily-resting-heart-rate"
				],
				"subscriptionCreatePolicy": "AUTOMATIC"
			}
		],
		"endpointAuthorization": {
			"secret": ("Basic " _ $SYSTEM.Encryption.Base64Encode("Fitbit2FHIR:" _ ..#GoogleSecret))
		}
	}

	do payload.%ToJSON(request.EntityBody)

	$$$ThrowOnError(..SendRequestSync(..GoogleAPI, request, .response))
	#dim response as Google.Response

	return {}.%FromJSON(response.EntityBody)
}

Storage Default
{
<Data name="AddOrUpdateUserDefaultData">
<Subscript>"AddOrUpdateUser"</Subscript>
<Value name="1">
<Value>GoogleProjectNumber</Value>
</Value>
<Value name="2">
<Value>GetUserData</Value>
</Value>
<Value name="3">
<Value>GoogleHealthAPI</Value>
</Value>
<Value name="4">
<Value>GoogleAPI</Value>
</Value>
</Data>
<DefaultData>AddOrUpdateUserDefaultData</DefaultData>
<Type>%Storage.Persistent</Type>
}

}
