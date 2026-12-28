/// Get Devices response
Class Fitbit.Api.Client.responses.getDevices Extends Fitbit.Api.Client.responses.GenericResponse [ ProcedureBlock ]
{

/// Implement operationId : getDevices
/// get /1/user/-/devices.json
Method LoadFromResponse(httpResponse As %Net.HttpResponse, caller As %String = "") As %Status
{
	set sc = $$$OK
	do ##super(httpResponse, caller)

	return sc
}

Storage Default
{
<Data name="getDevicesDefaultData">
<Subscript>"getDevices"</Subscript>
<Value name="1">
<Value>Devices</Value>
</Value>
</Data>
<DefaultData>getDevicesDefaultData</DefaultData>
<Type>%Storage.Persistent</Type>
}

}
