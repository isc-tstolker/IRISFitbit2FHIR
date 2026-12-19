/// Response for GET /v4/users/me/identity
/// Sample response:
/// {
///   "name": "users/me/identity",
///   "legacyUserId": "4D8CR2",
///   "healthUserId": "7956251254760918743"
/// }
Class Fitbit.Api.Client.responses.getIdentity Extends Fitbit.Api.Client.responses.GenericResponse [ ProcedureBlock ]
{

Method LoadFromResponse(httpResponse As %Net.HttpResponse, caller As %String = "") As %Status
{
	set sc = $$$OK
	do ##super(httpResponse, caller)
	return sc
}

Storage Default
{
<Data name="getIdentityDefaultData">
<Subscript>"getIdentity"</Subscript>
</Data>
<DefaultData>getIdentityDefaultData</DefaultData>
<Type>%Storage.Persistent</Type>
}

}
