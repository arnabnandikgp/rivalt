import ProgramProofs

/- Review the acceptance criteria and assumptions beside the result.
   The separate dependency audit and fresh check examine the proofs. -/
#print Program.OwnerOutput.Input
#print Program.OwnerAdmission.Meta
#print Program.OwnerAdmission.Linked
#print Program.OwnerErrors.Canonical
#print Program.OwnerOutput.Effects
#print Program.OwnerEvents.traceOf
#print Program.OwnerReceipt.visible
#print Program.OwnerReceipt.Matches
#print Venue.OwnerBook.Preserved
#print Venue.OwnerContract.CanAttach
#print Venue.OwnerContract.Attached
#check @Program.OwnerAdmission.commit
#check @Program.OwnerAdmission.acceptedImage
#check @Program.OwnerAdmission.refused
#check @Program.OwnerErrors.run
#check @Program.OwnerEvents.silent
#check @Program.OwnerReceipt.agrees
#print Program.OwnerProfile.Initialized
#check @Program.OwnerProfile.prepare
#check @Program.OwnerProfile.receipt
#check @Program.OwnerProfile.financial
#print Program.OwnerPair.Linked
#print Program.OwnerPair.Initialized
#print Program.OwnerClock.Aligned
#print Program.OwnerRetire.Matches
#print Program.OwnerPairSpec.Agrees
#check @Program.OwnerRetire.agrees
#check @Program.OwnerGrant.agrees
#check @Program.OwnerPairSpec.retirement
#check @Program.OwnerPairSpec.delegation
