Class FHIRObjectModel.Demo Extends %RegisteredObject
{

ClassMethod CreateFOM()
{

    #dim patient as HS.FHIRModel.R4.Patient
    #dim name as HS.FHIRModel.R4.HumanName
    #dim address as HS.FHIRModel.R4.Address
    #dim telecom as HS.FHIRModel.R4.ContactPoint

    set patient=##class(HS.FHIRModel.R4.Patient).%New()
    set patient.birthDate="16-08-1971"
    set patient.gender="female"
    

    // telecom
    do patient.IncludeTelecom()
    set telecom=patient.telecom.MakeEntry()
    set telecom.system="email"
    set telecom.value="anna.sulin@fhir.com"
    do patient.telecom.add(telecom)
    kill telecom
    set telecom=patient.telecom.MakeEntry()
    set telecom.system="phone"
    set telecom.use="home"
    set telecom.value="(+34) 93256 3000"
    do patient.telecom.add(telecom)


    do patient.IncludeAddress()
    set address = ##class(HS.FHIRModel.R4.Address).%New(0)
    do address.IncludeLine()
    do address.line.add("23 Carrer de Montcada")
    set address.city = "Barcelona" 
    set address.postalCode = "08003"
    set address.country = "Spain"
    do patient.address.add(address)

    do patient.IncludeName()
    set name = ##class(HS.FHIRModel.R4.HumanName).%New()
    set name.family = "Sulin"
    do name.IncludeGiven()
    do name.given.add("Anna")
    do patient.name.add(name)

    write patient.toString()
}

/// Create a patient resource
ClassMethod CreatePatientResource(ident As %String) As HS.FHIRModel.R4.Patient
{
    Set tStatus = $$$OK
    
    // must have a #dim for each Include* method used
    //#dim patient as HS.FHIRModel.R4.Patient
    #dim name as HS.FHIRModel.R4.HumanName
    #dim address as HS.FHIRModel.R4.Address
    #dim contact as HS.FHIRModel.R4.PatientX.Contact
    #dim telecom as HS.FHIRModel.R4.ContactPoint
    #dim identifier as HS.FHIRModel.R4.Identifier
    #dim coding as HS.FHIRModel.R4.Coding

    set patient=##class(HS.FHIRModel.R4.Patient).%New()
    do patient.IncludeName()  // must have a #dim for Patient to show the IncludeName method
                              // -> Set patient.name=##CLASS(HS.FHIRModel.R4.SeqOfHumanName).%New() - helper method

    // create a name object
    set name=patient.name.MakeEntry() //-> creates an actual HS.FHIRModel.R4.HumanName object
    set name.family="Skubach"
    do name.IncludeGiven()  // must have a #dim for HumanName to show the IncludeGiven method
    do name.given.add("Keren")
    do patient.name.add(name)

    set patient.gender="female"
    set patient.birthDate=$zdh("1971-08-16",3)
    // create address
    do patient.IncludeAddress()  // -> Set ..address=##CLASS(HS.FHIRModel.R4.SeqOfAddress).%New() - helper method
    set address=patient.address.MakeEntry() //-> creates an actual HS.FHIRModel.R4.Address object
    do address.IncludeLine()    // must have a #dim for Address to show the IncludeLine method
    do address.line.add("123 Main street")
    do address.line.add("abc")
    set address.city="Tel Aviv"
    set address.state="Israel"
    set address.postalCode="5591829"
    do patient.address.add(address)

    // create contact
    do patient.IncludeContact() // -> Set ..contact=##CLASS(HS.FHIRModel.R4.PatientX.SeqOfPatientXContact).%New() - helper method
    set contact=patient.contact.MakeEntry()  // > creates am actualHS.FHIRModel.R4.PatientX.Contact object
    
    // create telecom
    do contact.IncludeTelecom()     // must have a #dim for Contact to show the IncludeTelecom method
    set telecom =contact.telecom.MakeEntry()
    set telecom.system="phone"
    set telecom.value="+972-045-5277165"
    set telecom.use="mobile"
    do contact.telecom.add(telecom)
    do patient.contact.add(contact)

    // create identifier
    do patient.IncludeIdentifier()  // must have a #dim for Patient to show the IncludeIdentifier method
    set identifier=patient.identifier.MakeEntry()
    do identifier.IncludeType()
    do identifier.type.IncludeCoding() // must have a #dim for identifier to show the IncludeCoding method
    set coding=identifier.type.coding.MakeEntry() // must have a #dim for coding to show the coding properties
    set coding.code="MR"
    set coding.system="http://terminolog.hl7.org/CodeSystem.v2-00203"
    set identifier.type=coding
    set identifier.value=ident
    do patient.identifier.add(identifier)

    write patient.toString()
    Return patient
}

}
