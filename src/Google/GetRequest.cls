/// Google GET request
Class Google.GetRequest Extends BaseRequest
{

Property Method As %String(VALUELIST = ",GET") [ InitialExpression = "GET" ];

/// Load %Net.HttpRequest with this property object.
Method LoadHttpRequestObject(httpRequest As %Net.HttpRequest) As %Status
{

	return ##super(httpRequest)
}

Storage Default
{
<Data name="GetRequestDefaultData">
<Subscript>"GetRequest"</Subscript>
<Value name="1">
<Value>Start</Value>
</Value>
<Value name="2">
<Value>Limit</Value>
</Value>
</Data>
<DefaultData>GetRequestDefaultData</DefaultData>
<Type>%Storage.Persistent</Type>
}

}
