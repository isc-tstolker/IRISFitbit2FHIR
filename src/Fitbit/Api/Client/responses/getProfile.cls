Class Fitbit.Api.Client.responses.getProfile Extends Fitbit.Api.Client.responses.GenericResponse
{

XData profilesample [ MimeType = application/json ]
{
{
  "name": "users/7956251254760918743/profile",
  "age": 63,
  "membershipStartDate": {
    "year": 2016,
    "month": 3,
    "day": 10
  },
  "userConfiguredWalkingStrideLengthMm": 818,
  "userConfiguredRunningStrideLengthMm": 1058
}
}

/// Description
ClassMethod Test()
{
	set user = ##class(Fitbit.Api.Client.model.User).%New()
	set sc = user.%JSONImport(##class(%Dictionary.XDataDefinition).%OpenId($CLASSNAME() _ "||profilesample").Data)

	if $$$ISERR(sc)
	{
		w "JSONImport(): " _ $SYSTEM.Status.GetErrorText(sc)
	}

	set sc =  user.%JSONExportToString(.json)

	if $$$ISERR(sc)
	{
		w "JSONExportToString(): " _ $SYSTEM.Status.GetErrorText(sc)
	}

	w json
}

/// Implement operationId : getProfile
/// get /1/user/-/profile.json
Method LoadFromResponse(httpResponse As %Net.HttpResponse, caller As %String = "") As %Status
{
	set sc = $$$OK
	do ##super(httpResponse, caller)

	return sc
}

Storage Default
{
<Data name="getProfileDefaultData">
<Subscript>"getProfile"</Subscript>
<Value name="1">
<Value>User</Value>
</Value>
</Data>
<DefaultData>getProfileDefaultData</DefaultData>
<Type>%Storage.Persistent</Type>
}

}
