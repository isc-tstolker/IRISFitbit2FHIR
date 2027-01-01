Include Ensemble

/// Fitbit UserTokens - here we store the current Refresh token and current active token for known Fitbit users 
Class Fitbit.DB.UserTokens Extends %Persistent
{

/// UserId
Property UserId As %String;

Index UserIdIndex On UserId [ Unique ];

/// Health UserId
Property HealthUserId As %String;

Index HealthUserIdIndex On UserId [ Unique ];

/// PatientId, can be the Fitbit (legacy) Id if that exists
Property PatientId As %String;

/// Access Token
Property AccessToken As %String(MAXLEN = "");

/// Refresh Token
Property RefreshToken As %String(MAXLEN = "");

/// ExpiryDateTime
Property UTCExpiryDateTime As %String;

/// Scopes
Property Scopes As %String(MAXLEN = "");

/// Timezone
Property Timezone As %String;

/// LastSynchronized date everything was pulled
Property LastSynchronized As %String;

/// Email
Property email As %String(MAXLEN = "");

/// Name
Property name As %String(MAXLEN = "");

/// Given Name
Property given As %String(MAXLEN = "");

/// Family name
Property family As %String(MAXLEN = "");

/// Is Admin?
Property IsAdmin As %Boolean;

/// CreateOrUpdateUser
ClassMethod CreateOrUpdateUserFromToken(token As %DynamicObject, Output userId As %String) As %Status
{
    set decoded = $ZCONVERT($$$BASE64URLDECODE($PIECE(token."id_token", "." , 2)), "I", "UTF8")
    set claims = ##class(%DynamicAbstractObject).%FromJSON(decoded)

    #; $$$TRACE("Decoded claims: " _ claims.%ToJSON())
    #; set sample = {
    #;     "iss": "https://accounts.google.com",
    #;     "azp": "21595084277-sjf3mf1ug9poi69j1qtg78ac18i2rhhu.apps.googleusercontent.com",
    #;     "aud": "21595084277-sjf3mf1ug9poi69j1qtg78ac18i2rhhu.apps.googleusercontent.com",
    #;     "sub": "101341396543834406622",
    #;     "email": "tstolker@gmail.com",
    #;     "email_verified": true,
    #;     "at_hash": "jEd3SCBKbJRQzDzOVlhL_w",
    #;     "name": "Theo Stolker",
    #;     "picture": "https://lh3.googleusercontent.com/a/ACg8ocJ5BhFjV7O6dD0dnWqw6O7v8jiEr1LFSknGbWCAbEuV5FE8ZIs=s96-c",
    #;     "given_name": "Theo",
    #;     "family_name": "Stolker",
    #;     "iat": 1797605572,
    #;     "exp": 1797609172
    #; }

    set userId = claims."sub"

    if ..UserIdIndexExists(userId)
    {
        set userToken = ..UserIdIndexOpen(userId)
    }
    else
    {
        set userToken = ..%New()
        set userToken.UserId = userId
    }

    set userToken.email = claims."email"
    set userToken.name = claims."name"
    set userToken.given = claims."given_name"
    set userToken.family = claims."family_name"

    return ..UpdateUserFromToken(userToken, token)
}

/// UpdateUserFromToken
ClassMethod UpdateUserFromToken(userToken As Fitbit.DB.UserTokens, token As %DynamicObject) As %Status
{
    set userToken.AccessToken = token."access_token"
    if token."refresh_token" '= ""
    {
        set userToken.RefreshToken = token."refresh_token"
    }
    set timeinseconds = ##class(%OAuth2.Utils).TimeInSeconds($ZTIMESTAMP, (token."expires_in" - 10))
    set userToken.UTCExpiryDateTime = $ZDATETIME($ZDATETIMEH(timeinseconds, -2), 3, 5)
    set userToken.Scopes = token.scope

    return userToken.%Save()
}

/// Get Token for User
ClassMethod GetTokenForUser(userId As %String) As Fitbit.DB.UserTokens
{
    if ..UserIdIndexExists(userId)
    {
        return ..UserIdIndexOpen(userId)
    }

    return ""
}

/// Get the UserId for a Health User
ClassMethod GetUserIdForHealthUser(healthUserId As %String, Output patientId As %String) As %String
{

    if ..HealthUserIdIndexExists(healthUserId) 
    {
        #dim userToken As Fitbit.DB.UserTokens = ..HealthUserIdIndexOpen(healthUserId)
        
        set patientId = userToken.PatientId
        return userToken.UserId
    }

    set patientId = ""
    return ""
}

/// Get AccessToken for User
ClassMethod GetAccessTokenForUser(userId As %String) As %String
{
    if (userId [ "@") // email address
    {
		set result = ##class(%SQL.Statement).%ExecDirect(, "SELECT UserId FROM Fitbit_DB.UserTokens Where email = ?", userId)

		if result.%SQLCODE < 0
		{
			throw ##class(%Exception.SQL).CreateFromSQLCODE(result.%SQLCODE,result.%Message)
		}

		if 'result.%Next()
		{
			$$$ThrowOnError($$$ERROR($$$GeneralError, "No user with email address '" _ userId _ "' found"))
        }

        set userId = result.UserId
    }
    
    if ..UserIdIndexExists(userId) 
    {
        return ..GetToken(..UserIdIndexOpen(userId))
    }

    return ""
}

/// Get a valid token
ClassMethod GetToken(userToken As Fitbit.DB.UserTokens) As %String
{
    // Deal with token that is about to expire by refreshing it
    set now = ##class(%OAuth2.Utils).TimeInSeconds($ZTIMESTAMP, -10)
    set expiry = $ZDATETIME($ZDATETIMEH(userToken.UTCExpiryDateTime, 3, 5), -2)
    #; W "now: ",now,"; expiry: ",expiry,!
    #; $$$TRACE("now: "_now_" expiry: "_expiry)

    if now >= expiry
    {
        $$$TRACE("Token expired, now refreshing:")

        set token = ##class(Fitbit.Api.Client.OAuth2.Token).GetTokenUsingRefresh(userToken.RefreshToken, .sc)

        if $$$ISERR(sc)
        {
            $$$LOGERROR("GetTokenUsingRefresh failed: " _ sc)
            return ""
        }

        set sc = ..UpdateUserFromToken(userToken, token)

        if $$$ISERR(sc)
        {
            $$$LOGERROR("Update UserToken failed: " _ sc)
            return ""
        }
    }

    #; $$$TRACE("Returning AccessToken for user " _ userId _ ": " _ userToken.AccessToken)
    return userToken.AccessToken
}

/// Get scopes for User
ClassMethod GetScopesForUser(userId As %String, Output lastSynchronized As %String) As %String
{
    if ..UserIdIndexExists(userId)
    {
        #dim userToken as Fitbit.DB.UserTokens = ..UserIdIndexOpen(userId)

        set lastSynchronized = userToken.LastSynchronized

        return userToken.Scopes
    }

    return ""
}

/// Get timezone for User
ClassMethod UpdateTimezone(userId As %String, timezone As %String) As %Status
{
    set sc = $$$OK

    if ..UserIdIndexExists(userId)
    {
        #dim userToken as Fitbit.DB.UserTokens = ..UserIdIndexOpen(userId)

        set userToken.Timezone = timezone

        set sc = userToken.%Save()
    }

    return sc
}

/// Update Identity and LastSynchronized
ClassMethod UpdateIdentityAndLastSynchronized(userId As %String, lastSynchronized As %String, identity As %DynamicObject) As %Status
{
    set sc = $$$OK

    if ..UserIdIndexExists(userId)
    {
        #dim userToken as Fitbit.DB.UserTokens = ..UserIdIndexOpen(userId)

        if $ISOBJECT(identity)
        {
            set userToken.HealthUserId = identity.healthUserId
            set userToken.PatientId = identity.patientId
        }

        set userToken.LastSynchronized = lastSynchronized

        set sc = userToken.%Save()
    }

    return sc
}

/// Get timezone for User
ClassMethod GetTimezoneForUser(userId As %String, Output scopes As %String) As %String
{
    if ..UserIdIndexExists(userId)
    {
        #dim userToken as Fitbit.DB.UserTokens = ..UserIdIndexOpen(userId)
        set scopes = userToken.Scopes
        return userToken.Timezone
    }

    return ""
}

Storage Default
{
<Data name="UserTokensDefaultData">
<Value name="1">
<Value>%%CLASSNAME</Value>
</Value>
<Value name="2">
<Value>UserId</Value>
</Value>
<Value name="3">
<Value>AccessToken</Value>
</Value>
<Value name="4">
<Value>RefreshToken</Value>
</Value>
<Value name="5">
<Value>UTCExpiryDateTime</Value>
</Value>
<Value name="6">
<Value>Scopes</Value>
</Value>
<Value name="7">
<Value>Timezone</Value>
</Value>
<Value name="8">
<Value>LastSynchronized</Value>
</Value>
<Value name="9">
<Value>email</Value>
</Value>
<Value name="10">
<Value>name</Value>
</Value>
<Value name="11">
<Value>given</Value>
</Value>
<Value name="12">
<Value>family</Value>
</Value>
<Value name="13">
<Value>IsAdmin</Value>
</Value>
<Value name="14">
<Value>HealthUserId</Value>
</Value>
<Value name="15">
<Value>PatientId</Value>
</Value>
</Data>
<DataLocation>^Fitbit.DB.UserTokensD</DataLocation>
<DefaultData>UserTokensDefaultData</DefaultData>
<ExtentSize>1</ExtentSize>
<IdLocation>^Fitbit.DB.UserTokensD</IdLocation>
<IndexLocation>^Fitbit.DB.UserTokensI</IndexLocation>
<Property name="%%CLASSNAME">
<AverageFieldSize>2</AverageFieldSize>
<Selectivity>100.0000%</Selectivity>
</Property>
<Property name="%%ID">
<AverageFieldSize>3</AverageFieldSize>
<Selectivity>1</Selectivity>
</Property>
<Property name="AccessToken">
<AverageFieldSize>309</AverageFieldSize>
<Selectivity>100.0000%</Selectivity>
</Property>
<Property name="RefreshToken">
<AverageFieldSize>66</AverageFieldSize>
<Selectivity>100.0000%</Selectivity>
</Property>
<Property name="Scopes">
<AverageFieldSize>156</AverageFieldSize>
<Selectivity>100.0000%</Selectivity>
</Property>
<Property name="UTCExpiryDateTime">
<AverageFieldSize>27</AverageFieldSize>
<Selectivity>100.0000%</Selectivity>
</Property>
<Property name="UserId">
<AverageFieldSize>8</AverageFieldSize>
<Selectivity>1</Selectivity>
</Property>
<SQLMap name="IDKEY">
<BlockCount>-4</BlockCount>
</SQLMap>
<SQLMap name="UserIdIndex">
<BlockCount>-4</BlockCount>
</SQLMap>
<StreamLocation>^Fitbit.DB.UserTokensS</StreamLocation>
<Type>%Storage.Persistent</Type>
}

}
