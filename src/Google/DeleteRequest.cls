/// Google Post request
Class Google.DeleteRequest Extends BaseRequest
{

/// Method
Property Method As %String(VALUELIST = ",DELETE") [ InitialExpression = "DELETE" ];

Storage Default
{
<Type>%Storage.Persistent</Type>
}

}
