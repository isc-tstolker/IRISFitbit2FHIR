/// Google Post request
Class Google.PostRequest Extends BaseRequest
{

/// Method
Property Method As %String(VALUELIST = ",POST,PATCH") [ InitialExpression = "POST" ];

/// Request Body
Property EntityBody As %Stream.GlobalCharacter;

/// Load %Net.HttpRequest with this property object.
Method LoadHttpRequestObject(httpRequest As %Net.HttpRequest) As %Status
{
	do httpRequest.SetHeader("accept", "application/json")
	set httpRequest.ContentType = "application/json"
	set httpRequest.ContentCharset = "utf-8"

	return httpRequest.EntityBody.CopyFrom(..EntityBody)
}

Storage Default
{
<Data name="PostRequestDefaultData">
<Subscript>"PostRequest"</Subscript>
<Value name="1">
<Value>EntityBody</Value>
</Value>
</Data>
<DefaultData>PostRequestDefaultData</DefaultData>
<Type>%Storage.Persistent</Type>
}

}
