Include HS.FHIRServer

Class MyFHIRServer.Storage.SummaryOperation Extends (%RegisteredObject, HS.FHIRServer.Util.Bundle, HS.FHIRServer.Util.FHIRQueryUtils)
{

Property schema As HS.FHIRServer.Schema;

Property interactions As HS.FHIRServer.Storage.JsonAdvSQL.Interactions;

/// TO-DO set accoring to section parameter, if specified
/// holds the value of the _type parameter if specified 
Property type As %String [ InitialExpression = { $LISTBUILD("Observation") } ];

/// holds the value of the _since parameter if specified
/// Property since As %String;
/// holds the value of the profile parameter if specified
Property profile As %String [ InitialExpression = "http://hl7.org/fhir/uv/ips/StructureDefinition/Bundle-uv-ips" ];

/// holds the value of the identifier parameter if specified
Property identifier As %String;

/// holds the value of the included sections parameter if specified. If not specified, all sections are included.
/// the required sections are Problems, AllergysIntolerances, MedicationSummary
Property section As %String;

/// holds context for the $summary operation
Property context [ MultiDimensional, Transient ];

Property resultSet As HS.FHIRServer.Util.SearchResult [ InitialExpression = {##class(HS.FHIRServer.Util.SearchResult).Create()} ];

/// List of search parameters (resource type, search parameter name). These search
/// parameters are used for detecting and adding resources that are not in the
/// requested compartment but do refer to resources that are in the compartment.
Parameter referringSearchParams = {$ListBuild( $ListBuild("Provenance", "target") )};

/// list of Resource and top level property to be omitted when returned by the $summary operation
/// Useful to omit data that might not be relevant to the patient context, or could include data for other patients
/// Here we are removing the Group member list as it negatively impacts BulkFHIR performance, and includes
/// data for patients outside the context of the $summary request.
Parameter filterResourceProperty = {$ListBuild($ListBuild("Group","member"))};

/// @API Enumerate the name and url of each Operation supported by this class
ClassMethod AddSupportedOperations(pMap As %DynamicObject)
{
	If pMap.resource.Patient = "" {
		Set pMap.resource.Patient = []
	}
	Set patient = {"name": "summary" , "definition": "http://hl7.org/fhir/OperationDefinition/Patient-summary"}
	Do pMap.resource.Patient.%Push(patient)

    /*
    // Type scope: /Patient/$summary?identifier=...
    If '$IsObject(pMap.type) {
        Set pMap.type = {}
    }
    If '$IsObject(pMap.type.Patient) {
        Set pMap.type.Patient = []
    }
    Set op = {"name": "summary", "definition": "http://hl7.org/fhir/OperationDefinition/Patient-summary"}
    Do pMap.type.Patient.%Push(op)*/
}

/// Handle $summary at Type scope (e.g., GET /Patient/$summary?identifier=system|value)
ClassMethod FHIRTypeOpSummary(pService As HS.FHIRServer.API.Service, pRequest As HS.FHIRServer.API.Data.Request, pResponse As HS.FHIRServer.API.Data.Response)
{
    // Resolve patient ID from identifier, then delegate to instance-level processing
    Do ..FHIRInstanceOpSummary(pService, pRequest, pResponse)
}

/// Implementation of $summary (Instance scope - requires type and id)
ClassMethod FHIRInstanceOpSummary(pService As HS.FHIRServer.API.Service, pRequest As HS.FHIRServer.API.Data.Request, pResponse As HS.FHIRServer.API.Data.Response)
{
	// Specify the full class name because $ClassName() here is actually the BuiltInOperations class.
	Set inst = ..%New()
	Do inst.processSummary(pService, pRequest, pResponse)
}

/// This method:<br>
/// - Reads the root resource first. For example, GET /Patient/123/$summary first reads resource Patient/123.<br>
/// - If the resource is not found then returns Not Found.<br>
/// - Searches the specified compartment (patient, encounter, device, practitioner, relatedperson) for all
///   resources that are directly in the compartment for the resource. This means resources that have a
///   direct reference to the root resource.<br>
/// - For all of the resources found so far, recursively follows the references in them to add the referred-to
///   resources into the $summary result set.<br>
/// - For any search parameters specified in the referringSearchParams class parameter, adds resources that are
///   not directly in the current compartment, but refer to a resource that is in the current compartment.<br>
/// - Calls the current Interactions class PostProcessSearch() method.<br>
/// - Parses the final result set and adds all undeleted rows to the searchset Bundle and returns it.
Method processSummary(pService As HS.FHIRServer.API.Service, pRequest As HS.FHIRServer.API.Data.Request, ByRef pResponse As HS.FHIRServer.API.Data.Response)
{
	Set tSC = $$$OK

	$$$FSLog("$summary start")

	Set ..schema = pService.Schema
	Set ..interactions = pService.interactions
	
	// CapabilityStatement does not provide for specifying what params are actually supported.
    Set supportedParams = $ListBuild("_type","profile","identifier","section")
	
	Set newQueryString = ""
	Set queryParamsStatus = $$$OK

	// The Parameters collection here should be the product of an earlier, schema-less
	// call to HS.FHIRServer.API.Data.QueryParameters CreateFromQueryString(). Parse
	// the Parameters collection of objects to apply our own validation.
	For paramIndex = 1:1:pRequest.Parameters.Count()
    {
		#dim queryParameter as HS.FHIRServer.API.SearchQueryParameter = pRequest.Parameters.GetAt(paramIndex)
		Set paramName = queryParameter.name
		Set paramVal = queryParameter.value
		If '$ListFind(supportedParams, paramName) {
			$$$FHIRAddError(queryParamsStatus, $$$ERROR($$$HSFHIRErrParameterNotSupported, paramName, paramVal, $$$OutcomeInvalid(400)))
			
		} Else {
			Set newQueryString = newQueryString _ $Select(newQueryString'="":"&", 1:"") _ paramName _ "=" _ paramVal
			
			// for _type:
			// "One or more parameters, each containing one or more comma-delimited
			// FHIR resource types to include in the return resources. In the absence
			// of any specified types, the server returns all resource types"
			If paramName = "_type" {
				Set pos = 0,paramVal = $LISTFROMSTRING(paramVal)
				While $LISTNEXT(paramVal,pos,resourceType) {
					If '$LISTFIND(..type,resourceType) {
						Set ..type = ..type _ $LISTBUILD(resourceType)
					}
				}
			}

 			// https://build.fhir.org/ig/HL7/fhir-ips/en/OperationDefinition-summary.html
			// profile:
			// if not specified, the server returns an IPS bundle.
			If paramName = "profile" {
                if paramVal '= "" {
                    Set ..profile = paramVal
                }
			}

			// https://build.fhir.org/ig/HL7/fhir-ips/en/OperationDefinition-summary.html
            // identifier:
			If paramName = "identifier" {
                if paramVal '= "" { 
                    Set ..identifier = paramVal
                }
                if pRequest.Id = "" {
                    set pRequest.Id = ..FindResourceIdFromIdentifier(pService,"Patient",..identifier)
                }

			}

            // for section:
			// "One or more parameters, each containing one or more comma-delimited
			// FHIR Patient Summary sections to include in the return resources. In the absence
			// of any specified section, the server returns all sections"
			If paramName = "section" {
				Set pos = 0,paramVal = $LISTFROMSTRING(paramVal)

                // add required sections, don't need to worry the duplications, it will be filtered out in the while loop below
                // TODO TOTEST none required sections.
                set paramVal = $ListBuild("Problems","AllergysIntolerances","MedicationSummary")_paramVal 
				While $LISTNEXT(paramVal,pos,PSSection) {
					If '$LISTFIND(..section,PSSection) {
						Set ..section = ..section _ $LISTBUILD(PSSection)

                        // set resourceType for each section to be used in the search query
                        set resourceTypes = $CASE(PSSection,
                                            "Problems": "Condition",
                                            "AllergysIntolerances": "AllergyIntolerance",
                                            "MedicationSummary": "MedicationStatement, MedicationRequest, Medication",
                                            "Immunizations": "Immunization",
                                            "Results": "DiagnosticReport, Observation, Specimen, ImagingStudy",
                                            "HistoryOfProcedures": "Procedure",
                                            "MedicalDevices": "Device",
                                            :"")
                        
                        if resourceTypes '= "" {
                            Set pos = 0,resourceTypes = $LISTFROMSTRING(resourceTypes)
                            While $LISTNEXT(resourceTypes,pos,resourceType) {
                                If '$LISTFIND(..type,resourceType) {
                                    Set ..type = ..type _ $LISTBUILD(resourceType)
                                }
                            }
                        }

                        #; if resourceType '= "" {
                        #;     set resourceTypes = $select(resourceTypes'="":resourceTypes_",",1:"")_resourceType
                        #; }

					}
				}
                

                #; Set pos = 0,resourceTypes = $LISTFROMSTRING(resourceTypes)
				#; While $LISTNEXT(resourceTypes,pos,resourceType) {
				#; 	If '$LISTFIND(..type,resourceType) {
				#; 		Set ..type = ..type _ $LISTBUILD(resourceType)
				#; 	}
				#; }
			}

            if ..type '= "" {
                // always include Patient source for Patient Summary.
                If '$LISTFIND(..type, "Patient") {  
                    Set ..type = ..type _ $LISTBUILD("Patient")
                }
                // implement Device resource as Patient Summary author, it can be changed to other relavent resource types if needed.
                If '$LISTFIND(..type, "Device") {
                    set ..type = ..type _ $LISTBUILD("Device")
                }
            }
      
		}
	}

	$$$FSLog("$summary query string: " _ newQueryString )
	
	/// If Prefer:handling=strict, then throw if param validation fail.
	If pService.IsPreferStrictHandling(pRequest) {
		$$$ThrowOnError(queryParamsStatus)
	}
		
	// Only supported for resource types that have compartments	
	If '$$$IsCompartment(..schema, $$$CompartmentName(pRequest.Type)) {
		$$$ThrowFHIR("<HSFHIRErr>UnsupportedTypeForPatientSummary", pRequest.Type, $$$OutcomeInvalid(400))
	}
	
	// Search filtering and token flags
	Set filterUnauthorizedResources = pService.ConfigData.SearchFiltering
	Set hasAccessToken = (..interactions.oauth2TokenHandler.TokenString '= "")

	If ..type '= "" {
		do ..interactions.AddQueriedResourceTypes(..type)
	}
	else {
		do ..interactions.AddQueriedResourceTypes($lb("*"))
	}
	
	// Get the primary resource for the compartment (or throw if not present)
	#dim primaryResourceKey = pRequest.Type _ "/" _ pRequest.Id
	#dim primaryResource as %DynamicObject = ..interactions.Read(pRequest.Type, pRequest.Id)
	
	// If an OAuth 2.0 access token was provided with this request, verify
	// that the the token authorizes access to the primary resource. If not
	// authorized, the call will Throw to trigger an HTTP 403 response. This
	// matches the current implementation for FHIR read itself, which returns
	// HTTP 403 even when search filtering is ON.
	Do:hasAccessToken ..interactions.oauth2TokenHandler.VerifyStoredResourceAccess(pRequest.Type, pRequest.Id, "rs", 1)
	
	// Check to see if the consent processor eliminates the primary.  If so, throw a not-found error.
	if ' ..interactions.PostProcessRead(primaryResource) {
		$$$ThrowFHIR($$$HSFHIRErrResourceNotFound, pRequest.Type, pRequest.Id,$$$OutcomeNotFound)
	}

	// Prepare context for reference walking
	// Pre-set known references
	Set visitContext("callbackInstance") = $this
	Set visitContext("callbackMethod") = "OnReference"
	Set visitContext("schema") = ..schema
	Set visitContext("hasAccessToken") = hasAccessToken
	Set visitContext("filterUnauthorizedResources") = filterUnauthorizedResources
	
	// calculate the patient for this operation if relevant
	// this will be used to determine which Patient references should be
	// redacted in the OnReference callback method
	If (pRequest.Type = "Patient") {
		#; Set visitContext("PatientRef") =  primaryResourceKey
		Set ..context("PatientRef") =  primaryResourceKey
	}

	// Perform a compartment search on the resource type / id. Add it to the context so our ReferenceVisitor callback method can use it
	// Add referring resources, use _revinclude search logic
	Set queryString = ""
	
	If (..type '= "") {
		// strip out types not available to compartment search
		Set pos = 0,tType = ""
		While $LISTNEXT(..type,pos,resourceType) {
			If $$$IsTypeInCompartment(..schema, $ZCONVERT(pRequest.Type,"L"), resourceType) {
				Set tType = tType _ $SELECT(tType="":"",1:",") _ resourceType
			}
		}
		If (tType '= "") {
			Set queryString = queryString _ $SELECT(queryString="":"", 1:"&") _ "_type=" _ tType
		}
	}
	
	$$$FSLog("Query string before Search Interaction: " _ queryString)
	Set params = ##class(HS.FHIRServer.API.Data.QueryParameters).CreateFromQueryString(queryString, ..schema, "Resource")
	Set tResultSet = ..interactions.Search("Observation", pRequest.Type, pRequest.Id, params)

	While (tResultSet.NextUndeleted()) {
		// Only add resources that are the correct type, and haven't been visited yet
		Set resultRsrcKey = tResultSet.Key
		Continue:$DATA(..context("visited", resultRsrcKey))
		Set resultRsrcType = tResultSet.ResourceType
		If ((..type = "") || ($ListFind(..type, resultRsrcType))) {
			// Mark reference as 'visited'
			Set ..context("visited", resultRsrcKey) = ""
			Set resultRsrcId = tResultSet.ResourceId
			Set resultRsrcVId = tResultSet.VersionId
			If hasAccessToken {
				Try {
					// Assume that all rows are the current version of the resources.
					Do ..interactions.oauth2TokenHandler.VerifyStoredResourceAccess(resultRsrcType, resultRsrcId, "rs", 1)
				} Catch ex {
					Continue:(($$$IsExFHIRHttpOnly(ex,"403"))&&(filterUnauthorizedResources))
					Throw ex
				}
			}
			// Read each resource
			Set visitedRsrc = ..interactions.Read(resultRsrcType, resultRsrcId, resultRsrcVId)
			// Apply resource property filter (..#filterResourceProperty)
			Do ..FilterProperty(.visitedRsrc)
			Do ..resultSet.AddRow(resultRsrcKey, resultRsrcType, resultRsrcId, resultRsrcVId, "include")
			Set ..context("rsrcObj", resultRsrcKey) = visitedRsrc
			Set ..context("sharedOnly") = 0
			Do ##class(HS.FHIRServer.Util.ReferenceVisitor).VisitAll(visitedRsrc, .visitContext)
			Kill ..context("subsetted", resultRsrcKey)
		}
	}

	// Add referring resources
	Set ptr = 0
	While $ListNext(..#referringSearchParams, ptr, referringSearchParam) {		
		Set resourceType = $ListGet(referringSearchParam, 1)		
		Set searchParam = $ListGet(referringSearchParam, 2)
		// _type filter applies to referring resources too
		Continue:((..type'="")&&'$LISTFIND(..type, resourceType))
		Set queryString = queryString _ $SELECT(queryString="":"", 1:"&") _ "_revinclude=" _ resourceType _ ":" _ searchParam
	}
	Set params = ##class(HS.FHIRServer.API.Data.QueryParameters).CreateFromQueryString(queryString, ..schema, "Resource")
	Do ..interactions.SearchIncludes(..resultSet, params)

	While (..resultSet.NextUndeleted()) {
		Continue:$DATA(..context("visited", ..resultSet.Key))
		// Mark reference as 'visited'
		Set ..context("visited", ..resultSet.Key) = ""
		// Read each resource
		Set visitedRsrc = ..interactions.Read(..resultSet.ResourceType, ..resultSet.ResourceId, ..resultSet.VersionId)
		// Apply resource property filter (..#filterResourceProperty)
		Do ..FilterProperty(.visitedRsrc)
		Set ..context("rsrcObj", ..resultSet.Key) = visitedRsrc
		Set ..context("sharedOnly") = 1
		Do ##class(HS.FHIRServer.Util.ReferenceVisitor).VisitAll(visitedRsrc, .visitContext)
		Kill ..context("subsetted", ..resultSet.Key)
	}

	//Setup response bundle
	set tQueryURL = pRequest.BaseURL_"/"_pRequest.RequestPath
	If newQueryString '= "" {
		Set tQueryURL = tQueryURL _ "?" _ newQueryString
	}
	Set bundleUrls("self") = tQueryURL
	//Set bundle = ..CreateBundle("", "document", 0, .bundleUrls, ..schema)
    Set bundle = ..CreatePSBundle("", 0, , ..schema, ..profile)

    #; // refine the bundle to be a patient summary bundle
    #; set bundle = ..RefineBundle(bundle, ..profile)
	
	Set combinedStatus = $system.Status.AppendStatus(queryParamsStatus, tResultSet.SearchStatus)
	if $$$ISERR(combinedStatus) {
		Set outcome = ##class(HS.FHIRServer.Util.Outcome).CreateFromStatus(combinedStatus, .httpStatus)
		do ..AddBundleEntry(bundle, "", outcome, "outcome")
	}

    set compositionJson = ..CreateCompositionResource()
    set compositionFullUrl = "urn:uuid:"_compositionJson.id
    Do ..AddBundleEntry(bundle, compositionFullUrl, compositionJson,"")
    //Set bundle.total = (+bundle.total + 1)

	// moved summary over to the ..resultSet clean these up
	Kill tResultSet,tReferringResultSet

	// Allow PostProcessSearch to apply custom logic to the $summary results
	Do ..resultSet.%SetIterator(0)	
	Do ..interactions.PostProcessSearch(..resultSet, "")

	Do ..resultSet.%SetIterator(0)
	While (..resultSet.NextUndeleted()) {
		Set key = ..resultSet.ResourceType _ "/" _ ..resultSet.ResourceId
		
		Set fullUrl = pRequest.BaseURL _ "/" _ key
		Set json = ..context("rsrcObj", key)
		/*// Apply _since logic, don't add to results if the resource doesn't qualify
		If (..since'="") {
			// convert to $H format for calc
			Set lastUpdated = $ZDTH(json.meta.lastUpdated,3,7)
			Set since = $ZDTH(..since,3,7)
			If ($SYSTEM.SQL.Functions.DATEDIFF("second",since,lastUpdated) > 0) {
				Do ..AddBundleEntry(bundle, fullUrl, json, ..resultSet.Mode)
				Set bundle.total = (+bundle.total + 1)
			}
			Kill ..context("rsrcObj", key)
			Continue
		}*/
        
        // Update resource profiles for IPS and AU-PS - TODO (Observation should be handled differently)
        set resourceType = ..resultSet.ResourceType
        set AUPSProfileResourceTypes = $LISTBUILD("AllergyIntolerance","Condition", "Encounter","Immunization", "Medication", "MedicationRequest", "MedicationStatement", "Observation", "Organization", "Patient", "Practitioner", "PractitionerRole", "Procedure", "RelatedPerson")
        set IPSProfileResourceTypes = $LISTBUILD("AllergyIntolerance","Condition", "Device", "DiagnosticReport", "Observation", "ImagingStudy", "Immunization", "Medication", "MedicationRequest", "MedicationStatement", "Organization", "Patient", "Practitioner", "PractitionerRole", "Procedure", "Specimen")
        set AUProfilePrefix = "http://hl7.org.au/fhir/ps/StructureDefinition/au-ps-"
        set IPSProfilePrefix = "http://hl7.org/fhir/uv/ips/StructureDefinition/"
        set ProfileResourceTypes = ""
        set ProfilePrefix = ""

        if ..profile [ "au-ps" {
            set ProfilePrefix = AUProfilePrefix
            set ProfileResourceTypes = AUPSProfileResourceTypes
        } else{
            set ProfilePrefix = IPSProfilePrefix
            set ProfileResourceTypes = IPSProfileResourceTypes
        }
        if $LISTFIND(ProfileResourceTypes, resourceType) {
            Set profiles = $$$NewJSONArray
            if ..profile [ "au-ps" {
                set profile = ProfilePrefix_$ZCONVERT(resourceType,"L")
            } else {
                set profile = ProfilePrefix_resourceType_"-uv-ips"
            }
            Do profiles.%Push(profile)
            set json.meta.profile = profiles
        }

        // More update resource profiles for AU-PS
        if ..profile [ "au-ps" {
            if resourceType = "Observation" {
                // TODO
                // http://hl7.org.au/fhir/ps/StructureDefinition/au-ps-diagnosticresult-path
                // and
                // http://hl7.org.au/fhir/ps/StructureDefinition/au-ps-smokingstatus
            }
        }
        // More update resource profiles for IPS
        if ..profile [ "uv-ips" {
            if resourceType = "Flag" {
                set profiles = $$$NewJSONArray
                set profile = IPSProfilePrefix_"Flag-alert-uv-ips"
                Do profiles.%Push(profile)
                set json.meta.profile = profiles
            }
            if resourceType = "Observation" {
                // TODO 
            }
        }

		Do ..AddBundleEntry(bundle, fullUrl, json,"")
		//Set bundle.total = (+bundle.total + 1)
		Kill ..context("rsrcObj", key)
	}

    // TODO Get Device resource json and add it to the bundle for the author of the summary bundle.  
    // This is a placeholder until we have a better way to get the author resource.
    // It depends on the actual systems that are being used to generate the summary bundle. The logic should be handled elsewhere.
    // For now, we will just use a hardcoded Device resource.
    Set deviceJson =  ..interactions.Read("Device", "fhir-demo-device")
    Set fullUrl = pRequest.BaseURL _ "/Device/fhir-demo-device"
    Do ..AddBundleEntry(bundle, fullUrl, deviceJson,"")
    //Set bundle.total = (+bundle.total + 1)


    Do ..PostProcessSummaryBundle(.bundle)

	Set pResponse.Json = ..FinalizeBundle(bundle)
	Set pResponse.Status = 200
    

	$$$FSLog("$summary end")
	Return
}

/// Add any newly detected reference value to our set and recurse searching for references
/// from that referenced object.  
Method OnReference(ByRef pContext, pRefObj As %DynamicObject)
{
	Set tRefReference = pRefObj.reference
	Quit:tRefReference=""
	Set tTargetType = $Piece(tRefReference, "/", 1)
	Set tTargetId = $Piece(tRefReference, "/", 2)
	Set tKey = tTargetType _ "/" _ tTargetId
	// Regardless of whether the reference points to a resource type that is
	// not on the allowedResourceTypesList, and regardless of whether we are
	// getting only shared resource types, if there is a reference to a
	// Patient resource that is not our primary Patient we need to redact it
	// to protect PHI
	If ((tTargetType = "Patient") && ($Get(..context("PatientRef"))'="") && (..context("PatientRef") '= pContext("_va", "curId")) && ($Get(..context("PatientRef"))'=("Patient/"_tTargetId))) {
		Do pRefObj.%Remove("reference")
		Do pRefObj.%Set("display","Patient reference redacted by $summary; outside scope of operation")
		// Check and set a flag to prevent mulitple same SUBSETTED tag.
		If '$Get(..context("subsetted", pContext("_va", "curId"))) {
			Set rsrcObj = ..context("rsrcObj",pContext("_va", "curId"))
			Do ##class(HS.FHIRServer.Utils).Subsetted(rsrcObj,"Patient reference(s) redacted by $summary; outside scope of operation")
			Set ..context("subsetted", pContext("_va", "curId")) = 1
		}
		// Mark reference as 'visited'
		Set ..context("visited", tKey) = ""
		Quit
	}
	If ($Data(..context("visited", tKey)) = 0) {
		// Mark reference as 'visited'
		Set ..context("visited", tKey) = ""
		// Also, if context is allowing only shared resource types, then tTargetType must
		// be a shared resource type.
		//If ((..type = "") || ($ListFind(..type, tTargetType))) && (('$Get(..context("sharedOnly"))) || (..schema.IsSharedResourceType(tTargetType))) {
		If (('$Get(..context("sharedOnly"))) || (..schema.IsSharedResourceType(tTargetType))) {
			// If an OAuth 2.0 access token was provided with this request,
			// verify that the the token authorizes access to the resource
			// that is to be read. If not authorized, this will Throw to
			// trigger an HTTP 403 response if search filtering is OFF,
			// or will simply Return if search filter is ON.
			If pContext("hasAccessToken") {
				Try {
					Do ..interactions.oauth2TokenHandler.VerifyStoredResourceAccess(tTargetType, tTargetId, "rs", 1)
				} Catch ex {
					Return:($$$IsExFHIRHttpOnly(ex,"403"))&&(pContext("filterUnauthorizedResources"))
					Throw ex
				}
			}
			Set rsrcObj = ..interactions.FindResourceObject(tTargetType, tTargetId)
			if rsrcObj '= "" {
				// If a resource is getting pulled in and it's a member of a patient compartment
				// that is not "PatientRef" and is not also in "PatientRef" compartment we should exclude it.
				If '..schema.IsSharedResourceType(tTargetType) {
					Set patientCompartments = ..schema.GetCompartmentsArrayForResource(rsrcObj, "patient")
					Set exclude = $SELECT((patientCompartments.%Size()>0):1, 1:0)
					For i=0:1:patientCompartments.%Size()-1 {
						Set compartment = patientCompartments.%Get(i)
						If compartment = ..context("PatientRef") {
							Set exclude = 0
							Quit
						}
					}
					Quit:exclude
				}
				// Apply resource property filter (..#filterResourceProperty)
				Do ..FilterProperty(.rsrcObj)
				Set ..context("rsrcObj", tKey) = rsrcObj
				Do ##class(HS.FHIRServer.Util.ReferenceVisitor).VisitAll(rsrcObj, .pContext)
				Kill ..context("subsetted", tKey)
				If $IsObject(rsrcObj.meta) {
					Set versionId = rsrcObj.meta.versionId
				} Else {
					Set versionId = ""
				}
				Do ..resultSet.AddRow(tKey, tTargetType, tTargetId, versionId, "include")
			}
		}		
	}
}

/// parse the ..#filterResourceProperty parameter and remove any top level resource properties that are flagged to be
/// filtered from $summary results
Method FilterProperty(ByRef resourceObj As %DynamicObject) [ Private ]
{
	Set i = 0
	While $LISTNEXT(..#filterResourceProperty,i,filter) {
		Set resourceType = $LISTGET(filter,1)
		Set property = $LISTGET(filter,2)
		If resourceType = resourceObj.resourceType {
			// %Set is used before %Remove to avoid throwing a <MAXSTRING> error
			// won't need this work around once DP-420188 is complete
			Do resourceObj.%Set(property,"")
			Do resourceObj.%Remove(property)
			Do ##class(HS.FHIRServer.Utils).Subsetted(resourceObj,"$summary resource property filter")
		}
	}
}

/// Create a composition resource to be used as the root of the summary bundle
/// To be refined later (section references and text details)
Method CreateCompositionResource() As %DynamicObject [ Private ]
{
    #dim composition as %DynamicObject = $$$NewJSONObject
    set composition.resourceType = "Composition"
    set composition.meta = $$$NewJSONObject
    set composition.meta.profile = $$$NewJSONArray
    set profile = ..profile
    do composition.meta.profile.%Push(profile)
    set composition.text = $$$NewJSONObject
    set composition.text.status = "generated"
    set composition.text.div = "<div xmlns='http://www.w3.org/1999/xhtml'>Patient Summary Document</div>"

    set composition.id = $ZConvert($SYSTEM.Util.CreateGUID(),"L")
    set composition.status = "final"
    set composition.type = $$$NewJSONObject
    set composition.type.coding = $$$NewJSONArray
    set coding = $$$NewJSONObject
    do composition.type.coding.%Push(coding)
    set coding.system = "http://loinc.org"
    set coding.code = "60591-5"
    set coding.display = "Patient summary Document"
    
    set composition.subject = $$$NewJSONObject
    set composition.subject.reference = ""

    set composition.date = $ZDateTime($Horolog, 3, 7)

    set composition.author = $$$NewJSONArray
    set author = $$$NewJSONObject
    do composition.author.%Push(author)
    set author.reference = ""

    set composition.title = "Patient Summary Document"

    set composition.section = $$$NewJSONArray

    set section = $$$NewJSONObject
    do composition.section.%Push(section)
    set section.title = "Problems"
    set section.code = $$$NewJSONObject
    set section.code.coding = $$$NewJSONArray
    set coding = $$$NewJSONObject
    do section.code.coding.%Push(coding)
    set coding.system = "http://loinc.org"
    set coding.code = "11450-4"
    set coding.display = "Problem list - Reported"

    set section = $$$NewJSONObject
    do composition.section.%Push(section)
    set section.title = "Allergies and Intolerances"
    set section.code = $$$NewJSONObject
    set section.code.coding = $$$NewJSONArray
    set coding = $$$NewJSONObject
    do section.code.coding.%Push(coding)
    set coding.system = "http://loinc.org"
    set coding.code = "48765-2"
    set coding.display = "Allergies and adverse reactions Document"

    set section = $$$NewJSONObject
    do composition.section.%Push(section)
    set section.title = "Medications"
    set section.code = $$$NewJSONObject
    set section.code.coding = $$$NewJSONArray
    set coding = $$$NewJSONObject
    do section.code.coding.%Push(coding)
    set coding.system = "http://loinc.org"
    set coding.code = "10160-0"
    set coding.display = "History of Medication use Narrative"

    set section = $$$NewJSONObject
    do composition.section.%Push(section)
    set section.title = "Immunizations"
    set section.code = $$$NewJSONObject
    set section.code.coding = $$$NewJSONArray
    set coding = $$$NewJSONObject
    do section.code.coding.%Push(coding)
    set coding.system = "http://loinc.org"
    set coding.code = "11369-6"
    set coding.display = "History of Immunization note"

    set section = $$$NewJSONObject
    do composition.section.%Push(section)
    set section.title = "Results"
    set section.code = $$$NewJSONObject
    set section.code.coding = $$$NewJSONArray
    set coding = $$$NewJSONObject
    do section.code.coding.%Push(coding)
    set coding.system = "http://loinc.org"
    set coding.code = "30954-2"
    set coding.display = "Relevant diagnostic tests/laboratory data note"

    set section = $$$NewJSONObject
    do composition.section.%Push(section)
    set section.title = "History of Procedures"
    set section.code = $$$NewJSONObject
    set section.code.coding = $$$NewJSONArray
    set coding = $$$NewJSONObject
    do section.code.coding.%Push(coding)
    set coding.system = "http://loinc.org"
    set coding.code = "47519-4"
    set coding.display = "History of Procedures Document"

    set section = $$$NewJSONObject
    do composition.section.%Push(section)
    set section.title = "Medical Device"
    set section.code = $$$NewJSONObject
    set section.code.coding = $$$NewJSONArray
    set coding = $$$NewJSONObject
    do section.code.coding.%Push(coding)
    set coding.system = "http://loinc.org"
    set coding.code = "46264-8"
    set coding.display = "History of medical device use"

    set section = $$$NewJSONObject
    do composition.section.%Push(section)
    set section.title = "Vital Signs"
    set section.code = $$$NewJSONObject
    set section.code.coding = $$$NewJSONArray
    set coding = $$$NewJSONObject
    do section.code.coding.%Push(coding)
    set coding.system = "http://loinc.org"
    set coding.code = "8716-3"
    set coding.display = "Vital signs note"
    set section.text = $$$NewJSONObject
    set section.text.status = "generated"
    set section.text.div = "<div xmlns='http://www.w3.org/1999/xhtml'>Vital Signs</div>"
    set section.emptyReason = $$$NewJSONObject
    set section.emptyReason.coding = $$$NewJSONArray
    set coding = $$$NewJSONObject
    do section.emptyReason.coding.%Push(coding)
    set coding.system = "http://terminology.hl7.org/CodeSystem/list-empty-reason"
    set coding.code = "nilknown"
    set coding.display = "Nil Known"

    set section = $$$NewJSONObject
    do composition.section.%Push(section)
    set section.title = "History of Past Problems"
    set section.code = $$$NewJSONObject
    set section.code.coding = $$$NewJSONArray
    set coding = $$$NewJSONObject
    do section.code.coding.%Push(coding)
    set coding.system = "http://loinc.org"
    set coding.code = "11348-0"
    set coding.display = "History of Past illness note"
    set section.text = $$$NewJSONObject
    set section.text.status = "generated"
    set section.text.div = "<div xmlns='http://www.w3.org/1999/xhtml'>Past History of Illnesses</div>"
    set section.emptyReason = $$$NewJSONObject
    set section.emptyReason.coding = $$$NewJSONArray
    set coding = $$$NewJSONObject
    do section.emptyReason.coding.%Push(coding)
    set coding.system = "http://terminology.hl7.org/CodeSystem/list-empty-reason"
    set coding.code = "nilknown"
    set coding.display = "Nil Known"

    set section = $$$NewJSONObject
    do composition.section.%Push(section)
    set section.title = "Functional Status"
    set section.code = $$$NewJSONObject
    set section.code.coding = $$$NewJSONArray
    set coding = $$$NewJSONObject
    do section.code.coding.%Push(coding)
    set coding.system = "http://loinc.org"
    set coding.code = "47420-5"
    set coding.display = "Functional status assessment note"
    set section.text = $$$NewJSONObject
    set section.text.status = "generated"
    set section.text.div = "<div xmlns='http://www.w3.org/1999/xhtml'>Functional Status</div>"
    set section.emptyReason = $$$NewJSONObject
    set section.emptyReason.coding = $$$NewJSONArray
    set coding = $$$NewJSONObject
    do section.emptyReason.coding.%Push(coding)
    set coding.system = "http://terminology.hl7.org/CodeSystem/list-empty-reason"
    set coding.code = "nilknown"
    set coding.display = "Nil Known"

    set section = $$$NewJSONObject
    do composition.section.%Push(section)
    set section.title = "Plan of Care"
    set section.code = $$$NewJSONObject
    set section.code.coding = $$$NewJSONArray
    set coding = $$$NewJSONObject
    do section.code.coding.%Push(coding)
    set coding.system = "http://loinc.org"
    set coding.code = "18776-5"
    set coding.display = "Plan of care note"
    set section.text = $$$NewJSONObject
    set section.text.status = "generated"
    set section.text.div = "<div xmlns='http://www.w3.org/1999/xhtml'>Plan of Care</div>"
    set section.emptyReason = $$$NewJSONObject
    set section.emptyReason.coding = $$$NewJSONArray
    set coding = $$$NewJSONObject
    do section.emptyReason.coding.%Push(coding)
    set coding.system = "http://terminology.hl7.org/CodeSystem/list-empty-reason"
    set coding.code = "nilknown"
    set coding.display = "Nil Known"

    set section = $$$NewJSONObject
    do composition.section.%Push(section)
    set section.title = "Social History"
    set section.code = $$$NewJSONObject
    set section.code.coding = $$$NewJSONArray
    set coding = $$$NewJSONObject
    do section.code.coding.%Push(coding)
    set coding.system = "http://loinc.org"
    set coding.code = "29762-2"
    set coding.display = "Social history note"
    set section.text = $$$NewJSONObject
    set section.text.status = "generated"
    set section.text.div = "<div xmlns='http://www.w3.org/1999/xhtml'>Social History</div>"
    set section.emptyReason = $$$NewJSONObject
    set section.emptyReason.coding = $$$NewJSONArray
    set coding = $$$NewJSONObject
    do section.emptyReason.coding.%Push(coding)
    set coding.system = "http://terminology.hl7.org/CodeSystem/list-empty-reason"
    set coding.code = "nilknown"
    set coding.display = "Nil Known"

    set section = $$$NewJSONObject
    do composition.section.%Push(section)
    set section.title = "History of Pregnancies"
    set section.code = $$$NewJSONObject
    set section.code.coding = $$$NewJSONArray
    set coding = $$$NewJSONObject
    do section.code.coding.%Push(coding)
    set coding.system = "http://loinc.org"
    set coding.code = "10162-6"
    set coding.display = "History of pregnancies Narrative"
    set section.text = $$$NewJSONObject
    set section.text.status = "generated"
    set section.text.div = "<div xmlns='http://www.w3.org/1999/xhtml'>Pregnancy History</div>"
    set section.emptyReason = $$$NewJSONObject
    set section.emptyReason.coding = $$$NewJSONArray
    set coding = $$$NewJSONObject
    do section.emptyReason.coding.%Push(coding)
    set coding.system = "http://terminology.hl7.org/CodeSystem/list-empty-reason"
    set coding.code = "nilknown"
    set coding.display = "Nil Known"

    set section = $$$NewJSONObject
    do composition.section.%Push(section)
    set section.title = "Advance Directives"
    set section.code = $$$NewJSONObject
    set section.code.coding = $$$NewJSONArray
    set coding = $$$NewJSONObject
    do section.code.coding.%Push(coding)
    set coding.system = "http://loinc.org"
    set coding.code = "42348-3"
    set coding.display = "Advance healthcare directives"
    set section.text = $$$NewJSONObject
    set section.text.status = "generated"
    set section.text.div = "<div xmlns='http://www.w3.org/1999/xhtml'>Advance Directives</div>"
    set section.emptyReason = $$$NewJSONObject
    set section.emptyReason.coding = $$$NewJSONArray
    set coding = $$$NewJSONObject
    do section.emptyReason.coding.%Push(coding)
    set coding.system = "http://terminology.hl7.org/CodeSystem/list-empty-reason"
    set coding.code = "nilknown"
    set coding.display = "Nil Known"

    set section = $$$NewJSONObject
    do composition.section.%Push(section)
    set section.title = "Alerts"
    set section.code = $$$NewJSONObject
    set section.code.coding = $$$NewJSONArray
    set coding = $$$NewJSONObject
    do section.code.coding.%Push(coding)
    set coding.system = "http://loinc.org"
    set coding.code = "104605-1"
    set coding.display = "Alert"
    set section.text = $$$NewJSONObject
    set section.text.status = "generated"
    set section.text.div = "<div xmlns='http://www.w3.org/1999/xhtml'>Alerts</div>"
    set section.emptyReason = $$$NewJSONObject
    set section.emptyReason.coding = $$$NewJSONArray
    set coding = $$$NewJSONObject
    do section.emptyReason.coding.%Push(coding)
    set coding.system = "http://terminology.hl7.org/CodeSystem/list-empty-reason"
    set coding.code = "nilknown"
    set coding.display = "Nil Known"

    set section = $$$NewJSONObject
    do composition.section.%Push(section)
    set section.title = "Patient Story"
    set section.code = $$$NewJSONObject
    set section.code.coding = $$$NewJSONArray
    set coding = $$$NewJSONObject
    do section.code.coding.%Push(coding)
    set coding.system = "http://loinc.org"
    set coding.code = "81338-6"
    set coding.display = "Patient Goals, preferences, and priorities for care experience'"
    set section.text = $$$NewJSONObject
    set section.text.status = "generated"
    set section.text.div = "<div xmlns='http://www.w3.org/1999/xhtml'>Patient Story</div>"
    set section.emptyReason = $$$NewJSONObject
    set section.emptyReason.coding = $$$NewJSONArray
    set coding = $$$NewJSONObject
    do section.emptyReason.coding.%Push(coding)
    set coding.system = "http://terminology.hl7.org/CodeSystem/list-empty-reason"
    set coding.code = "nilknown"
    set coding.display = "Nil Known"

    Quit composition
}

/// fix all the entry.reference, text.status and taxt.div for the sections
ClassMethod RefineComposition(ByRef pBundle As %DynamicObject, ByRef CompositionElementMap)
{
    // Build a lookup of fullUrl -> resource for narrative generation
    Kill resourceByRef
    Set resIter = pBundle.entry.%GetIterator()
    While resIter.%GetNext(.rIdx, .resEntry) {
        Set res = resEntry.resource
        Continue:'$IsObject(res)
        Set resourceByRef(resEntry.fullUrl) = res
    }
    
    Set iter = pBundle.entry.%GetIterator()
    While iter.%GetNext(.idx, .entry) {
        Set resource = entry.resource
        Continue:'$IsObject(resource)
        Continue:resource.resourceType'="Composition"
        
        // Set subject reference (Patient)
        If $Get(CompositionElementMap("Patient")) '= "" {
            Set patientRef = $ListGet(CompositionElementMap("Patient"), 1)
            Set resource.subject.reference = patientRef
        }
        
        // Set author reference (Device)
        If $Get(CompositionElementMap("Author")) '= "" {
            Set authorRef = $ListGet(CompositionElementMap("Author"), 1)
            Set author = resource.author.%Get(0)
            If $IsObject(author) {
                Set author.reference = authorRef
            }
        }
        
        // Add entry references to matching sections
        Set sectionIter = resource.section.%GetIterator()
        While sectionIter.%GetNext(.sIdx, .section) {
            Set title = section.title
            Set refList = $Get(CompositionElementMap(title))
            If refList '= "" {
                // Remove emptyReason since we have entries
                Do section.%Remove("emptyReason")
                // Add entry array with references
                Set section.entry = $$$NewJSONArray
                Set ptr = 0
                Set divContent = ..GenerateSectionNarrative(title, refList, .resourceByRef)
                While $ListNext(refList, ptr, ref) {
                    Set entryRef = $$$NewJSONObject
                    Set entryRef.reference = ref
                    Do section.entry.%Push(entryRef)
                }
                // Set text narrative
                Set section.text = $$$NewJSONObject
                Set section.text.status = "generated"
                Set section.text.div = "<div xmlns='http://www.w3.org/1999/xhtml'>" _ divContent _ "</div>"
            }
            Else {
                // No entries â set emptyReason to nilknown
                Set section.emptyReason = $$$NewJSONObject
                Set section.emptyReason.coding = $$$NewJSONArray
                Set coding = $$$NewJSONObject
                Do section.emptyReason.coding.%Push(coding)
                Set coding.system = "http://terminology.hl7.org/CodeSystem/list-empty-reason"
                Set coding.code = "nilknown"
                Set coding.display = "Nil Known"
                // Set text narrative
                Set section.text = $$$NewJSONObject
                Set section.text.status = "generated"
                Set section.text.div = "<div xmlns='http://www.w3.org/1999/xhtml'> No information available </div>"
            }
        }
        
        Return
    }
}

ClassMethod GenerateSectionNarrative(pTitle As %String, pRefList As %List, ByRef pResourceByRef) As %String
{
    If pTitle = "Problems" {
        Set html = "<table><thead><tr><th>Condition</th><th>Status</th><th>Onset</th></tr></thead><tbody>"
        Set ptr = 0
        While $ListNext(pRefList, ptr, ref) {
            If '$Data(pResourceByRef(ref), res) Continue
            Set display = ..GetCodeDisplay(res.code)
            Set status = res.clinicalStatus.coding.%Get(0).code
            Set onset = res.onsetDateTime
            Set html = html _ "<tr><td>" _ ..EscapeHtml(display) _ "</td><td>" _ ..EscapeHtml(status) _ "</td><td>" _ ..EscapeHtml(onset) _ "</td></tr>"
        }
        Set html = html _ "</tbody></table>"
    }
    ElseIf pTitle = "Allergies and Intolerances" {
        Set html = "<table><thead><tr><th>Allergen</th><th>Category</th><th>Criticality</th></tr></thead><tbody>"
        Set ptr = 0
        While $ListNext(pRefList, ptr, ref) {
            If '$Data(pResourceByRef(ref), res) Continue
            Set display = ..GetCodeDisplay(res.code)
            Set category = ""
            If $IsObject(res.category) && (res.category.%Size() > 0) {
                Set category = res.category.%Get(0)
            }
            Set criticality = res.criticality
            Set html = html _ "<tr><td>" _ ..EscapeHtml(display) _ "</td><td>" _ ..EscapeHtml(category) _ "</td><td>" _ ..EscapeHtml(criticality) _ "</td></tr>"
        }
        Set html = html _ "</tbody></table>"
    }
    ElseIf pTitle = "Medications" {
        Set html = "<table><thead><tr><th>Medication</th><th>Status</th><th>Date</th></tr></thead><tbody>"
        Set ptr = 0
        While $ListNext(pRefList, ptr, ref) {
            If '$Data(pResourceByRef(ref), res) Continue
            Set display = ..GetCodeDisplay(res.medicationCodeableConcept)
            If display = "" {
                Set display = res.medicationReference.display
            }
            Set status = res.status
            Set dateVal = res.authoredOn
            Set html = html _ "<tr><td>" _ ..EscapeHtml(display) _ "</td><td>" _ ..EscapeHtml(status) _ "</td><td>" _ ..EscapeHtml(dateVal) _ "</td></tr>"
        }
        Set html = html _ "</tbody></table>"
    }
    ElseIf pTitle = "Immunizations" {
        Set html = "<table><thead><tr><th>Vaccine</th><th>Status</th><th>Date</th></tr></thead><tbody>"
        Set ptr = 0
        While $ListNext(pRefList, ptr, ref) {
            If '$Data(pResourceByRef(ref), res) Continue
            Set display = ..GetCodeDisplay(res.vaccineCode)
            Set status = res.status
            Set dateVal = res.occurrenceDateTime
            Set html = html _ "<tr><td>" _ ..EscapeHtml(display) _ "</td><td>" _ ..EscapeHtml(status) _ "</td><td>" _ ..EscapeHtml(dateVal) _ "</td></tr>"
        }
        Set html = html _ "</tbody></table>"
    }
    ElseIf pTitle = "Results" {
        Set html = "<table><thead><tr><th>Test</th><th>Value</th><th>Date</th></tr></thead><tbody>"
        Set ptr = 0
        While $ListNext(pRefList, ptr, ref) {
            If '$Data(pResourceByRef(ref), res) Continue
            Set display = ..GetCodeDisplay(res.code)
            Set value = ..GetObservationValue(res)
            Set dateVal = res.effectiveDateTime
            Set html = html _ "<tr><td>" _ ..EscapeHtml(display) _ "</td><td>" _ ..EscapeHtml(value) _ "</td><td>" _ ..EscapeHtml(dateVal) _ "</td></tr>"
        }
        Set html = html _ "</tbody></table>"
    }
    ElseIf pTitle = "History of Procedures" {
        Set html = "<table><thead><tr><th>Procedure</th><th>Status</th><th>Date</th></tr></thead><tbody>"
        Set ptr = 0
        While $ListNext(pRefList, ptr, ref) {
            If '$Data(pResourceByRef(ref), res) Continue
            Set display = ..GetCodeDisplay(res.code)
            Set status = res.status
            Set dateVal = res.performedDateTime
            If dateVal = "" && $IsObject(res.performedPeriod) {
                Set dateVal = res.performedPeriod.start
            }
            Set html = html _ "<tr><td>" _ ..EscapeHtml(display) _ "</td><td>" _ ..EscapeHtml(status) _ "</td><td>" _ ..EscapeHtml(dateVal) _ "</td></tr>"
        }
        Set html = html _ "</tbody></table>"
    }
    ElseIf pTitle = "Medical Device" {
        Set html = "<table><thead><tr><th>Device</th><th>Type</th><th>Status</th></tr></thead><tbody>"
        Set ptr = 0
        While $ListNext(pRefList, ptr, ref) {
            If '$Data(pResourceByRef(ref), res) Continue
            Set display = ..GetCodeDisplay(res.type)
            Set deviceName = ""
            If $IsObject(res.deviceName) && (res.deviceName.%Size() > 0) {
                Set deviceName = res.deviceName.%Get(0).name
            }
            If deviceName '= "" {
                Set display = deviceName
            }
            Set status = res.status
            Set html = html _ "<tr><td>" _ ..EscapeHtml(display) _ "</td><td>" _ ..GetCodeDisplay(res.type) _ "</td><td>" _ ..EscapeHtml(status) _ "</td></tr>"
        }
        Set html = html _ "</tbody></table>"
    }
    Else {
        // Fallback for other sections
        Set html = "<ul>"
        Set ptr = 0
        While $ListNext(pRefList, ptr, ref) {
            Set html = html _ "<li>" _ ref _ "</li>"
        }
        Set html = html _ "</ul>"
    }
    Return html
}

ClassMethod GetCodeDisplay(pCodeableConcept As %DynamicObject) As %String
{
    If '$IsObject(pCodeableConcept) Return ""
    If $IsObject(pCodeableConcept.coding) && (pCodeableConcept.coding.%Size() > 0) {
        Set display = pCodeableConcept.coding.%Get(0).display
        If display '= "" Return display
        Return pCodeableConcept.coding.%Get(0).code
    }
    If pCodeableConcept.text '= "" Return pCodeableConcept.text
    Return ""
}

ClassMethod GetObservationValue(pObs As %DynamicObject) As %String
{
    If pObs.valueQuantity '= "" && $IsObject(pObs.valueQuantity) {
        Set val = pObs.valueQuantity.value
        Set unit = pObs.valueQuantity.unit
        Return val _ " " _ unit
    }
    If $IsObject(pObs.valueCodeableConcept) {
        Return ..GetCodeDisplay(pObs.valueCodeableConcept)
    }
    If pObs.valueString '= "" {
        Return pObs.valueString
    }
    Return ""
}

ClassMethod EscapeHtml(pText As %String) As %String
{
    If pText = "" Return ""
    Set pText = $Replace(pText, "&", "&amp;")
    Set pText = $Replace(pText, "<", "&lt;")
    Set pText = $Replace(pText, ">", "&gt;")
    Return pText
}

/*
/// TO-DO Refine the bundle to be a patient summary bundle, adding the profile to the bundle meta.profile array
ClassMethod RefineBundle(pBundle As %DynamicObject, pProfile As %String) As %DynamicObject
{
     // if no profile specified, default to IPS
    If pProfile = "" {
        Set pProfile = "http://hl7.org/fhir/uv/ips/StructureDefinition/uv-ips-summary"
    }
    // add profile to the bundle
    Set profiles = $$$NewJSONArray
    Do profiles.%Push(pProfile)
    set pBundle.meta = $$$NewJSONObject
    set pBundle.meta.profile = profiles
    
    Return pBundle
}
*/
/// Creates a %DynamicObject with the first standard elements of a FHIR Bundle resource: resourceType, id, type, timestamp, total, link, entry.<br>
/// This method is intended to be used in conjunction with the methods AddBundleEntry and FinalizeBundle.<br>
/// <br>
/// Input:<br>
/// <li>pIdentifier   : An Identifier (http://hl7.org/fhir/r4/datatypes.html#Identifier) %DynamicObject representing a unique identifier.
/// <li>pType         : (required) Bundle type.
/// <li>pTotal        : If search, the total number of matches.
/// <li>pUrls         : A Multidimensional Array mapping link relationship to URL
///                     pUrls(relationship) = url.  Possible relationship values are:
///                     "first", "previous", "self", "next", and "last".
/// <li>pSchema		  : The FHIR schema object.
/// <br><br>
/// Returns: A FHIR Bundle resource as a %DynamicObject.
ClassMethod CreatePSBundle(pIdentifier As %DynamicObject, pTotal As %String, ByRef pUrls, pSchema As HS.FHIRServer.Schema, pProfile As %String) As %DynamicObject
{
	#dim bundle as %DynamicObject = $$$NewJSONObject
	Set bundle.resourceType = "Bundle"
	Set bundle.id = $ZConvert($SYSTEM.Util.CreateGUID(),"L")
	Set bundle.type = "document"
	if +$Extract(pSchema.FHIRVersion) > 3 {
		Set bundle.timestamp = $ZDateTime($Horolog, 3, 7)
	}

	set identifier  = $$$NewJSONObject
    set identifier.system = "https://www.intersystems.com.au/FHIRDemo"
	if (pIdentifier '= "") {
		Set identifier.value = pIdentifier
	}
    else {
        Set identifier.value = $ZConvert($SYSTEM.Util.CreateGUID(),"L")
    }
    set bundle.identifier = identifier

	#; if (pTotal '= "" ) {
	#; 	Do bundle.%Set("total", pTotal, "number")	
	#; }
	if $D(pUrls) > 9 {
		Set links = $$$NewJSONArray
		for relation = "first", "previous", "self", "next", "last" {
			if ($D(pUrls(relation), urlValue) = 1) {
				Set link = $$$NewJSONObject
				Do links.%Push(link)
				Set link.relation = relation
				Set link.url = urlValue
			}
		}
		if (links.%Size() > 0) {
			Set bundle.link = links
		}
	}

    #; // if no profile specified, default to IPS
    #; If pProfile = "" {
    #;     Set pProfile = "http://hl7.org/fhir/uv/ips/StructureDefinition/Bundle-uv-ips"
    #; }

    // add profile to the bundle
    Set profiles = $$$NewJSONArray
    Do profiles.%Push(pProfile)
    set bundle.meta = $$$NewJSONObject
    set bundle.meta.profile = profiles


	Set bundle.entry = $$$NewJSONArray
	Quit bundle
}

ClassMethod PostProcessSummaryBundle(ByRef pBundle As %DynamicObject)
{
    // Initiate Composition Eliment ve Resuorce Map, using the section titles in the Composition.
    Set CompositionElementList = $ListBuild(
    "Patient",
    "Author",
    "Problems",
    "Allergies and Intolerances",
    "Medications",
    "Immunizations",
    "Results",
    "History of Procedures",
    "Medical Device",
    "Vital Signs",
    "History of Past Problems",
    "Functional Status",
    "Plan of Care",
    "Social History",
    "History of Pregnancies",
    "Advance Directives",
    "Alerts",
    "Patient Story"
    )

    set sectionMap = ""
    Set ptr = 0
    While $ListNext(CompositionElementList, ptr, title) {
        Set CompositionElementMap(title) = ""
    }

    // Update all fullUrl values to urn:uuid: and rewrite internal references to match
    Do ..RewriteBundleUrls(.pBundle, .CompositionElementMap)

    Do ..RefineComposition(.pBundle, .CompositionElementMap)
    Quit
}

/// Update all fullUrl values to urn:uuid: and rewrite internal references to match
ClassMethod RewriteBundleUrls(ByRef pBundle As %DynamicObject, ByRef CompositionElementMap)
{
    If '$IsObject(pBundle.entry) Quit
    
    // Phase 1: Build a map of old reference -> new urn:uuid
    // map(oldRef) = urn:uuid:<guid>
    Kill map
    Set iter = pBundle.entry.%GetIterator()
    While iter.%GetNext(.idx, .entry) {
        Set resource = entry.resource
        Continue:'$IsObject(resource)
        
        Set resourceType = resource.resourceType
        Set resourceId = resource.id
        Continue:resourceType=""
        Continue:resourceId=""
        
        Set oldRef = resourceType _ "/" _ resourceId
        Set uuid = $ZCONVERT($System.Util.CreateGUID(), "L")
        Set newRef = "urn:uuid:" _ uuid
        Set map(oldRef) = newRef
        
        // Also map fullUrl if it was an absolute URL
        Set oldFullUrl = entry.fullUrl
        If oldFullUrl '= "" {
            Set map(oldFullUrl) = newRef
        }
        
        // Update fullUrl
        Set entry.fullUrl = newRef
        Set entry.resource.id = uuid


        // set sectionMap for composition (only sections without emptyReason/nilknown) - only for required and recommended sections
        If resourceType = "Patient" {
            Set CompositionElementMap("Patient") = $Get(CompositionElementMap("Patient")) _ $ListBuild(newRef)
        }
        ElseIf resourceType = "Device" {
            If resourceId = "fhir-demo-device" //hard-coded for the demo use case
            {
                Set CompositionElementMap("Author") = $Get(CompositionElementMap("Author")) _ $ListBuild(newRef)
            }
            Else {
                Set CompositionElementMap("Medical Device") = $Get(CompositionElementMap("Medical Device")) _ $ListBuild(newRef)
            }
        }
        ElseIf resourceType = "Condition" {
            Set clinicalStatus = ""
            If $IsObject(resource.clinicalStatus) && $IsObject(resource.clinicalStatus.coding) && (resource.clinicalStatus.coding.%Size() > 0) {
                Set clinicalStatus = resource.clinicalStatus.coding.%Get(0).code
            }
            Set verificationStatus = ""
            If $IsObject(resource.verificationStatus) && $IsObject(resource.verificationStatus.coding) && (resource.verificationStatus.coding.%Size() > 0) {
                Set verificationStatus = resource.verificationStatus.coding.%Get(0).code
            }
            If (clinicalStatus '= "inactive") && (clinicalStatus '= "resolved") && (verificationStatus '= "entered-in-error") {
                Set CompositionElementMap("Problems") = $Get(CompositionElementMap("Problems")) _ $ListBuild(newRef)
            }
        }
        ElseIf resourceType = "AllergyIntolerance" {
            Set clinicalStatus = ""
            If $IsObject(resource.clinicalStatus) && $IsObject(resource.clinicalStatus.coding) && (resource.clinicalStatus.coding.%Size() > 0) {
                Set clinicalStatus = resource.clinicalStatus.coding.%Get(0).code
            }
            Set verificationStatus = ""
            If $IsObject(resource.verificationStatus) && $IsObject(resource.verificationStatus.coding) && (resource.verificationStatus.coding.%Size() > 0) {
                Set verificationStatus = resource.verificationStatus.coding.%Get(0).code
            }
            If (clinicalStatus '= "inactive") && (clinicalStatus '= "resolved") && (verificationStatus '= "entered-in-error") {
                Set CompositionElementMap("Allergies and Intolerances") = $Get(CompositionElementMap("Allergies and Intolerances")) _ $ListBuild(newRef)
            }
        }
        ElseIf resourceType = "MedicationStatement" {
            Set status = resource.status
            If (status = "active") || (status = "intended") || (status = "unknown") || (status = "on-hold") {
                Set CompositionElementMap("Medications") = $Get(CompositionElementMap("Medications")) _ $ListBuild(newRef)
            }
        }
        ElseIf resourceType = "MedicationRequest" {
            Set status = resource.status
            If (status = "active") || (status = "unknown") || (status = "on-hold") {
                Set CompositionElementMap("Medications") = $Get(CompositionElementMap("Medications")) _ $ListBuild(newRef)
            }
        }
        ElseIf resourceType = "Immunization" {
            Set status = resource.status
            If status '= "entered-in-error" {
                Set CompositionElementMap("Immunizations") = $Get(CompositionElementMap("Immunizations")) _ $ListBuild(newRef)
            }
        }
        ElseIf resourceType = "Observation" {
            Set status = resource.status
            Set category = ""
            If $IsObject(resource.category) && (resource.category.%Size() > 0) {
                Set catObj = resource.category.%Get(0)
                If $IsObject(catObj.coding) && (catObj.coding.%Size() > 0) {
                    Set category = catObj.coding.%Get(0).code
                }
            }
            If (status '= "preliminary") && (category = "laboratory") {
                Set CompositionElementMap("Results") = $Get(CompositionElementMap("Results")) _ $ListBuild(newRef)
            }
        }
        ElseIf resourceType = "DiagnosticReport" {
            Set CompositionElementMap("Results") = $Get(CompositionElementMap("Results")) _ $ListBuild(newRef)
        }
        ElseIf resourceType = "Procedure" {
            Set status = resource.status
            If (status '= "entered-in-error") && (status '= "not-done") {
                Set CompositionElementMap("History of Procedures") = $Get(CompositionElementMap("History of Procedures")) _ $ListBuild(newRef)
            }
        }
        /*ElseIf resourceType = "Consent" {
            Set status = resource.status
            If status = "active" {
                Set CompositionElementMap("Advance Directives") = $Get(CompositionElementMap("Advance Directives")) _ $ListBuild(newRef)
            }
        }*/
        
    }
        
    // Phase 2: Walk all entries and rewrite references
    Set iter = pBundle.entry.%GetIterator()
    While iter.%GetNext(.idx, .entry) {
        Set resource = entry.resource
        Continue:'$IsObject(resource)
        Do ..RewriteReferences(resource, .map)
    }
}

/// Recursively walk a FHIR resource and rewrite any "reference" fields that match the map
ClassMethod RewriteReferences(pObj As %DynamicAbstractObject, ByRef pMap)
{
    If pObj.%IsA("%DynamicArray") {
        Set iter = pObj.%GetIterator()
        While iter.%GetNext(.idx, .val) {
            If $IsObject(val) {
                Do ..RewriteReferences(val, .pMap)
            }
        }
    }
    ElseIf pObj.%IsA("%DynamicObject") {
        // Check if this object has a "reference" property that needs rewriting
        Set ref = pObj.reference
        If ref '= "" {
            // Try exact match first (e.g., "Patient/123")
            If $Data(pMap(ref)) {
                Set pObj.reference = pMap(ref)
            }
            Else {
                // Handle versioned references like "Patient/123/_history/1"
                Set baseRef = $Piece(ref, "/_history", 1)
                If $Data(pMap(baseRef)) {
                    Set pObj.reference = pMap(baseRef)
                }
            }
        }
        
        // Recurse into all properties
        Set iter = pObj.%GetIterator()
        While iter.%GetNext(.key, .val) {
            If $IsObject(val) {
                Do ..RewriteReferences(val, .pMap)
            }
        }
    }
}

/// system and value logic may need to be refined
/// for now support both are not empty
ClassMethod FindResourceIdFromIdentifier(pService As HS.FHIRServer.API.Service, resourceType As %String, identifier As %String) As %String
{
    Set searchTable = pService.strategy.GetSearchTable(resourceType, "identifier")
    Set system = $Piece(identifier, "|", 1)
    Set value = $Piece(identifier, "|", 2)
    Set sql = "SELECT Key FROM " _ searchTable _ " WHERE value_System = ? AND value_Value = ?"
    Set stmt = ##class(%SQL.Statement).%New()
    Set sc = stmt.%Prepare(sql)
    $$$ThrowOnError(sc)
    Set rs = stmt.%Execute(system, value)
    If rs.%Next() {
        Set resourceKey = rs.%Get("Key")
        Return $Piece(resourceKey, "/", 2)
    }
    Return ""
}

}
