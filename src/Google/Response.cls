/// Google Response
Class Google.Response Extends Ens.Response
{

Property EntityBody As %Stream.GlobalCharacter;

Property HTTPResponseCode As %String;

Property Headers As array Of %String(MAXLEN = 128, TRUNCATE = 1);

/// Load from response
Method LoadFromResponse(httpResponse As %Net.HttpResponse) As %Status
{
	set sc = $$$OK
	set ..HTTPResponseCode = httpResponse.StatusCode
	do ..EntityBody.CopyFrom(httpResponse.Data)

	if '##class(Fitbit.Api.HTTPStatusHelper).HTTPStatusIsOK(..HTTPResponseCode)
	{
		$$$LOGERROR("Received error status: " _ ..HTTPResponseCode _ "; message is '" _ ..EntityBody.Read() _ "'")
	}

	set key = ""
	for
    {
		set key = $Order(httpResponse.Headers(key), 1, headerValue)

		if key = ""
        {
            quit
        }

		do ..Headers.SetAt(headerValue, key)
	}

	return sc
}

Storage Default
{
<Data name="Headers">
<Attribute>Headers</Attribute>
<Structure>subnode</Structure>
<Subscript>"Google.Response.Headers"</Subscript>
</Data>
<Data name="ResponseDefaultData">
<Subscript>"Response"</Subscript>
<Value name="1">
<Value>EntityBody</Value>
</Value>
<Value name="2">
<Value>HTTPResponseCode</Value>
</Value>
</Data>
<DefaultData>ResponseDefaultData</DefaultData>
<Type>%Storage.Persistent</Type>
}

}
