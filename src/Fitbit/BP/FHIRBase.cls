Include HS.FHIRServer

/// Base process used as superclass for processes that want top handle FHIR
Class Fitbit.BP.FHIRBase Extends (Ens.BusinessProcess, Fitbit.Util.FHIRClientHelper)
{

Parameter FitbitIdentifierSystem = "https://www.fitbit.com/identifiers/user-id";

Parameter HealthIdentifierSystem = "https://health.googleapis.com/identifiers/user-id";

Parameter DeviceIdentifierSystem = "https://health.googleapis.com/identifiers/DeviceId";

Parameter ObservationIdentifierSystem = "https://health.googleapis.com/identifiers/logId";

Parameter Steps = "41950-7|Number of steps in 24 Hours, Measured|/d";

Parameter Heartrateresting = "40443-4|Heart rate - resting|/min";

Parameter Calories = "41979-6|Calories burned in 24 Hours, Calc|kcal/d";

Parameter SessionApplication As STRING = "/fitbitfhir";

/// Where to send the FHIR requests
Property FHIRInterop As Ens.DataType.ConfigName [ InitialExpression = "FHIRInterop" ];

Parameter SETTINGS = "FHIRInterop:Basic";

/// Execute a FHIR Search and return the Bundle
Method GetFHIRResource(resourceType As %String, id As %String) As %DynamicObject
{
	#dim request as HS.FHIRServer.Interop.Request = ##class(HS.FHIRServer.Interop.Request).%New()
    set request.Request.SessionApplication = ..#SessionApplication
    set request.Request.RequestMethod = "GET" 
    set request.Request.RequestPath = resourceType _ "/" _ id
    set request.Request.ResponseFormatCode = $$$FHIRContentCodeJSON
    
    return ..SendFHIRRequest(request)
}

/// Get single FHIR resource
Method GetSingleFHIRResource(resourceType As %String, query As %String, ByRef vars As %String) As %DynamicObject
{
	set bundle = ..FHIRSearch(resourceType, query, .vars)

	return ..FindResourceInBundle(bundle, resourceType)
}

/// Execute a FHIR Search and return the Bundle
Method FHIRSearch(resourceType As %String, query As %String, ByRef vars As %String) As %DynamicObject
{
	#dim request as HS.FHIRServer.Interop.Request = ##class(HS.FHIRServer.Interop.Request).%New()
	set queryString = ..PrepareQuery(resourceType, query, .vars, .requestPath)
    set request.Request.SessionApplication = ..#SessionApplication
    set request.Request.RequestMethod = "GET" 
    set request.Request.RequestPath = requestPath
    set request.Request.QueryString = queryString
    set request.Request.ResponseFormatCode = $$$FHIRContentCodeJSON
    
    return ..SendFHIRRequest(request)
}

/// Update FHIR resource
Method UpdateFHIRResource(resource As %DynamicObject, key As %String)
{
	if (..SendFHIRResource("PUT", resource, key) = "")
	{
		$$$ThrowOnError($$$ERROR($$$GeneralError, "Failed to save key in the FHIR Store"))
	}
}

/// Delete a FHIR resource
Method DeleteFHIRResource(key As %String)
{
	if (..SendFHIRResource("DELETE", , key) = "")
	{
		$$$ThrowOnError($$$ERROR($$$GeneralError, "Failed to DELETE key in the FHIR Store"))
	}
}

/// Send a FHIR resource to the target system
Method SendFHIRResource(method As %String, resource As %DynamicObject = "", requestPath As %String, queryString As %String = "") As %DynamicObject
{
	#dim request as HS.FHIRServer.Interop.Request = ##class(HS.FHIRServer.Interop.Request).%New()
    set request.Request.SessionApplication = ..#SessionApplication
    set request.Request.RequestMethod = method
    set request.Request.RequestPath = requestPath
    set request.Request.QueryString = queryString
    set request.Request.RequestFormatCode = $$$FHIRContentCodeJSON
    set request.Request.ResponseFormatCode = $$$FHIRContentCodeJSON

    if $ISOBJECT(resource)
    {
        set request.QuickStreamId = ##class(Fitbit.Util.QuickStreamHelper).CreateQuickStream(resource)
    }
    
    return ..SendFHIRRequest(request)
}

/// POST or PUT a FHIR Interop Request to the designated Hospital Connector
/// Send a FHIR Interop Request to the designated Hospital Connector
Method SendFHIRRequest(pRequest As HS.FHIRServer.Interop.Request) As %DynamicObject
{
    $$$ThrowOnError(..SendRequestSync(..FHIRInterop, pRequest, .response))

    #dim response as HS.FHIRServer.Interop.Response

	#dim reply as %DynamicObject = ##class(Fitbit.Util.QuickStreamHelper).ReadQuickstream(response.QuickStreamId)

    if '##class(Fitbit.Api.HTTPStatusHelper).HTTPStatusIsOK(response.Response.Status)
    {
        $$$LOGERROR("Status=" _ response.Response.Status _ "; json='" _ reply.%ToJSON() _ "'" )
		return ""
    }

    return reply
}

XData sampleDeviceResponse [ MimeType = application/json ]
{
{
  "pairedDevices": [
    {
      "name": "users/7956251254760918743/pairedDevices/2430439086",
      "deviceType": "TRACKER",
      "batteryStatus": "Empty",
      "lastSyncTime": "2026-12-28T07:41:17Z",
      "deviceVersion": "MobileTrack",
      "features": [
        "DISTANCE",
        "CALORIES",
        "STEPS"
      ]
    },
    {
      "name": "users/7956251254760918743/pairedDevices/2941466004",
      "deviceType": "TRACKER",
      "batteryStatus": "Medium",
      "batteryLevel": 57,
      "lastSyncTime": "2026-12-28T08:30:15Z",
      "deviceVersion": "Charge 6",
      "macAddress": "4C73AFB18C6E",
      "features": [
        "SLEEP",
        "STATUS_CHARACTERISTIC",
        "TUTORIAL_SUPPORTED",
        "TRACKER_CHANNEL_CHARACTERISTIC",
        "SPO2",
        "ACTIVE_MINUTES",
        "BONDING",
        "TIME_SERVICE",
        "GPS",
        "NIGHTTIME_OXYGEN_SATURATION",
        "INTERNAL_DEVICE_TEMPERATURE",
        "YOUTUBE_MUSIC_SUPPORTED",
        "ACTIVE_ZONE_MINUTES",
        "CALORIES",
        "BAT_SIGNAL",
        "FINITE_IMPROBABILITY",
        "APP_SYNC",
        "ASPEN_SUPPORTED",
        "PING_CHARACTERISTIC",
        "MOBILE_TO_DEVICE_DEEPLINK",
        "AUTOCUES",
        "DISTANCE",
        "PAYMENTS",
        "HEART_RATE",
        "GROK",
        "MOBILE_DATA",
        "EVENT_BASED_SYNC_SUPPORTED",
        "GALLERY",
        "LIVE_DATA",
        "SEDENTARY_TIME",
        "CONNECTED_GPS",
        "INACTIVITY_ALERTS",
        "LOCATION_HINT",
        "DOMAIN_KEY_SYNC",
        "ADVERTISES_SERIAL",
        "SMART_SLEEP",
        "ESTIMATED_OXYGEN_VARIATION",
        "AUTOSTRIDE",
        "STEPS"
      ]
    },
    {
      "name": "users/7956251254760918743/pairedDevices/FX177283C8F844",
      "deviceType": "SCALE",
      "batteryStatus": "High",
      "batteryLevel": 77,
      "lastSyncTime": "2026-12-28T07:13:07Z",
      "deviceVersion": "Aria 2"
    }
  ]
}
}

/// Save Device
Method SaveDevice(patientId As %String, googleDevice As Fitbit.Api.Client.model.Device)
{
    set id = patientId _ "." _ $PIECE(googleDevice.name, "/", *)

	set device = {
		"resourceType": "Device",
		"id": (id),
		"identifier": [
			{
				"system": (..#DeviceIdentifierSystem),
				"value": (id)
			}
		],
		"status": "active",
        "serialNumber": ($PIECE(googleDevice.name, "/", *)),
        "deviceName": [
            {
                "name": (googleDevice.deviceVersion),
                "type": "model-name"
            }
        ],
        "type": {
            "text": (googleDevice.deviceType)
        },
        "property": [
            {
                "type": {
                    "text": "BatteryLevel"
                },
                "valueCode": [
                    {
                        "text": (googleDevice.batteryStatus)
                    }
                ]
            }
        ],
        "patient": {
            "reference": ("Patient/" _ patientId)
        },
        "note": [
            {
                "time": (googleDevice.lastSyncTime),
                "text": ("Last synced at " _ $REPLACE($EXTRACT(googleDevice.lastSyncTime, 1, 19), "T", " "))
            }
        ]
	}

    if googleDevice.batteryLevel '= ""
    {
        set device.property.%Get(0).valueQuantity = [ {
                "value": (googleDevice.batteryLevel),
                "unit": "%",
                "system" : "http://unitsofmeasure.org",
                "code" : "%"
            } ]
    }

    do ..UpdateFHIRResource(device, "Device/" _ id)
}

/// Save Activity Time-Based Measure Observations for the specified day
Method SaveActivityObservations(patientId As %String, date As %String, activities As Fitbit.Api.Client.model.Activities)
{
    set today = $ZDATE($HOROLOG, 3)
    set start = ..FormatDateTime(date _ "T00:00:00", timezone)

    if (date = today)
    {
        set end = ..FormatDateTime($ZDATETIME($HOROLOG, 3, 5), timezone)
        set status = "preliminary"
    }
    else
    {
        set end = ..FormatDateTime(date _ "T23:59:59", timezone)
        set status = "final"
    }

    do SaveActivityObservation(patientId, "steps", start, end, activities.Summary.Steps, status)
    do SaveActivityObservation(patientId, "calories", start, end, activities.Summary.CaloriesOut, status)

    if activities.Summary.RestingHeartRate '= ""
    {
        do SaveActivityObservation(patientId, "heartrateresting", start, end, activities.Summary.RestingHeartRate, status)
    }
}

/// Save range of observations
Method SaveActivityObservationRange(patientId As %String, timezone As %String, valueList As Fitbit.Api.Client.model.ActivityResourceValueList, activity As %String)
{
    for index = 1:1:valueList.Values.Count()
    {
        #dim value as Fitbit.Api.Client.model.ActivityResourceValue = valueList.Values.GetAt(index)

        set start = ..FormatDateTime(value.DateTime _ "T00:00:00", timezone)
        set end = ..FormatDateTime(value.DateTime _ "T23:59:59", timezone)

        do SaveActivityObservation(patientId, activity, start, end, +value.Value, "final")
    }
}

/// Helper to save Activity Observation
Method SaveActivityObservation(patientId As %String, activity As %String, start As %String, end As %String, value As %Numeric, status As %String = "final")
{
    set id = patientId _ "." _ activity _ "." _ $EXTRACT(start, 1, 10)
    set codeDisplayUnit = $PARAMETER(, activity)
	set observation = {
		"resourceType": "Observation",
		"id": (id),
		"identifier": [
			{
				"system": (..#ObservationIdentifierSystem),
				"value": (id)
			}
		],
		"status": (status),
		"category": [ {
                "coding": [ {
                        "system": "http://terminology.hl7.org/CodeSystem/observation-category",
                        "code": "activity"
                    }
                ]
            }
		],
		"code": {
            "coding": [ {
                    "system": "http://loinc.org",
                    "code": ($PIECE(codeDisplayUnit, "|", 1)),
                    "display": ($PIECE(codeDisplayUnit, "|", 2))
                }
            ]
        },
        "subject": {
            "reference": ("Patient/" _ patientId)
        },
        "effectivePeriod": {
            "start": (start),
            "end": (end)
        },
        "performer": [ {
                "reference": ("Patient/" _ patientId)
            }
        ],
        "valueQuantity": {
            "value": (value),
            "unit": ($PIECE(codeDisplayUnit, "|", 3)),
            "system" : "http://unitsofmeasure.org",
            "code" : ($PIECE(codeDisplayUnit, "|", 3))
        }
	}

    do ..UpdateFHIRResource(observation, "Observation/" _ id)
}

/// Store the Height kept in the users profile as a Height Observation and todays date
Method CreateOrUpdateHeightObservation(patientId As %String, heightDataPoint As %DynamicObject)
{
    set id = patientId _ ".height"

	set observation = {
		"resourceType": "Observation",
		"id": (id),
		"identifier": [
			{
				"system": (..#ObservationIdentifierSystem),
				"value": (id)
			}
		],
		"status": "final",
		"category": [
            {
                "coding": [
                    {
                        "system": "http://terminology.hl7.org/CodeSystem/observation-category",
                        "code": "vital-signs"
                    }
                ]
            }
		],
		"code": {
            "coding": [
                {
                    "system": "http://loinc.org",
                    "code": "3137-7",
                    "display": "Body height Measured"
                }
            ]
        },
        "subject": {
            "reference": ("Patient/" _ patientId)
        },
        "effectiveDateTime": (heightDataPoint.height.sampleTime.physicalTime),
        "performer": [
            {
                "reference": ("Patient/" _ patientId)
            }
        ],
        "valueQuantity": {
            "value": (heightDataPoint.height.heightMillimeters / 1000.0),
            "unit": "cm",
            "system" : "http://unitsofmeasure.org",
            "code" : "cm"
        }
	}

    do ..UpdateFHIRResource(observation, "Observation/" _ id)
}

/// Save a weight Observation from a Google Health API weightDataPoint
Method SaveWeightObservation(patientId As %String, weightDataPoint As %DynamicObject, height as %Numeric, fatPercentage as %Numeric)
{
	set id = patientId _ "." _ $PIECE(weightDataPoint.name, "/", *)
    set weight = weightDataPoint.weight.weightGrams / 1000.0
    set bmi = ##class(Fitbit.BP.GetUserData).CalculateBMI(weight, height)

	set observation = {
		"resourceType": "Observation",
		"id": (id),
		"identifier": [
			{
				"system": (..#ObservationIdentifierSystem),
				"value": (id)
			}
		],
		"status": "final",
		"category": [
            {
                "coding": [
                    {
                        "system": "http://terminology.hl7.org/CodeSystem/observation-category",
                        "code": "vital-signs"
                    }
                ]
            }
		],
		"code": {
            "coding": [
                {
                    "system": "http://loinc.org",
                    "code": "43143-7",
                    "display": "Weighing device panel"
                }
            ]
        },
        "subject": {
            "reference": ("Patient/" _ patientId)
        },
		"effectiveDateTime": (weightDataPoint.weight.sampleTime.physicalTime),
        "performer": [
            {
                "reference": ("Patient/" _ patientId)
            }
        ],
        "device": {
            "display": (weightDataPoint.dataSource.platform _ " " _ weightDataPoint.dataSource.device.displayName)
        },
        "component": [
            {
                "code": {
                    "coding": [
                        {
                            "system": "http://loinc.org",
                            "code": "3141-9",
                            "display": "Body weight Measured"
                        }
                    ]
                },
                "valueQuantity": {
                    "value": (weight),
                    "unit": "kg",
                    "system" : "http://unitsofmeasure.org",
                    "code" : "kg"
                }
            },
            {
                "code": {
                    "coding": [
                        {
                            "system": "http://loinc.org",
                            "code": "39156-5",
                            "display": "Body mass index (BMI) [Ratio]"
                        }
                    ]
                },
                "valueQuantity": {
                    "value": (bmi),
                    "unit": "kg/m2",
                    "system" : "http://unitsofmeasure.org",
                    "code" : "kg/m2"
                }
            }
        ]
	}

    if fatPercentage '= ""
    {
        do observation.component.%Push({
                "code": {
                    "coding": [
                        {
                            "system": "http://loinc.org",
                            "code": "41982-0",
                            "display": "Percentage of body fat Measured"
                        }
                    ]
                },
                "valueQuantity": {
                    "value": (fatPercentage),
                    "unit": "%",
                    "system" : "http://unitsofmeasure.org",
                    "code" : "%"
                }
            })        
    }

    do ..UpdateFHIRResource(observation, "Observation/" _ id)
}

/// Use Python to determine the proper timezone offset
ClassMethod FormatDateTime(fitbitdatetime As %String, timezone As %String = "Europe/Amsterdam") As %String [ Language = python ]
{
    import tzdata
    from zoneinfo import ZoneInfo
    from datetime import datetime

    dt = datetime.fromisoformat(fitbitdatetime).replace(tzinfo=ZoneInfo(timezone))
    return dt.isoformat()
}

Storage Default
{
<Data name="FHIRBaseDefaultData">
<Subscript>"FHIRBase"</Subscript>
<Value name="1">
<Value>FHIRInterop</Value>
</Value>
</Data>
<DefaultData>FHIRBaseDefaultData</DefaultData>
<Type>%Storage.Persistent</Type>
}

}
