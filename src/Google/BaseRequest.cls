/// Google request
Class Google.BaseRequest Extends Ens.Request
{

Property Method As %String(VALUELIST = ",GET,POST,PATCH,DELETE") [ InitialExpression = "POST" ];

/// API Path, e.g. "/projects/irisfitbit2fhir/subscribers"
Property Path As %String(MAXLEN = 2500);

/// Load %Net.HttpRequest with this property object.
Method LoadHttpRequestObject(httpRequest As %Net.HttpRequest) As %Status
{
	do httpRequest.SetHeader("accept", "application/json")

	return $$$OK
}

Storage Default
{
<Data name="BaseRequestDefaultData">
<Subscript>"BaseRequest"</Subscript>
<Value name="1">
<Value>Method</Value>
</Value>
<Value name="2">
<Value>Path</Value>
</Value>
</Data>
<DefaultData>BaseRequestDefaultData</DefaultData>
<Type>%Storage.Persistent</Type>
}

}
