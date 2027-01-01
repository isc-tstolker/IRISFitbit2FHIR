Include Ensemble

/// Business logic class defined by OpenAPI in Fitbit.Api.v1.spec<br/>
Class Fitbit.Api.v1.impl Extends Fitbit.Api.RestHelper [ ProcedureBlock ]
{

/// If ExposeServerExceptions is true, then details of internal errors will be exposed.
Parameter ExposeServerExceptions = 1;

/// Get Swagger spec of this API
ClassMethod OpenAPI() As %DynamicObject
{
	#dim %request As %CSP.Request

	set specification = {}.%FromJSON(##class(%Dictionary.XDataDefinition).%OpenId(..%PackageName()_".spec||OpenAPI").Data)
	
	; Dynamically place host in response
	set specification.host = %request.GetCgiEnv("HTTP_HOST")
	
	; If called without https, change the scheme
	if '%request.Secure
    {
        Set specification.schemes = ["http"]
    }
	
	return specification
}

/// Handle Notifications<br/>
/// The method arguments hold values for:<br/>
///     notifications, List of Notifications<br/>
ClassMethod HandleNotifications(notifications As %DynamicObject) As %String
{
    if '($DATA(%request.CgiEnvs("HTTP_AUTHORIZATION"), authorization) && ..CheckAuthorization(authorization))
    {
        if (notifications.type = "verification")
        {
            $$$LOGINFO("Google Verification without Authoriation received")
        }
        else
        {
            $$$LOGERROR("Notification received without Authoriation")
        }

        do ..%SetStatusCode(..#HTTP401UNAUTHORIZED)
        return "" 
    }

    do ..%SetStatusCode(..#HTTP201CREATED)

    if (notifications.type = "verification")
    {
        $$$LOGINFO("Google Verification with Authorization received")
        return ""
    }

    $$$LOGINFO("Google Notification received")
    $$$TRACE(notifications.%ToJSON())

    #dim tService as Fitbit.BS.StartProcessService

    set sc = ##class(Ens.Director).CreateBusinessService(##class(Fitbit.BS.StartProcessService).#ServiceName, .tService)

    if $$$ISERR(sc)
    {
        $$$LOGERROR("CreateBusinessService: " _ $SYSTEM.Status.GetErrorText(sc))
        return ""
    }

    #dim request as Fitbit.Msg.NotificationRequest = ##class(Fitbit.Msg.NotificationRequest).%New()

    do notifications.%ToJSON(request.Payload)

    do tService.ProcessInput(request)

    return ""
}

/// Check the Authorization
ClassMethod CheckAuthorization(authorization As %String) As %Boolean
{
    if ($PIECE(authorization, " ") '= "Basic")
    {
        return 0
    }

    set usernameAndPassword = $SYSTEM.Encryption.Base64Decode(($PIECE(authorization, " ", 2)))

    if ($PIECE(usernameAndPassword, ":", 1) '= "Fitbit2FHIR" )
    {
        return 0
    }

    if ($PIECE(usernameAndPassword, ":", 2) '= ##class(Fitbit.BP.AddOrUpdateUser).#GoogleSecret)
    {
        return 0
    }

    return 1
}

}