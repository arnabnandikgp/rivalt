import PlacementIndividualAliasSetup
import PlacementIndividualCoverage

namespace Program.PlacementIndividualAliasAdmission
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open GovernInput
open AccountView (keyPtr dataPtr)
open PlacementBankInput (slots rows)
open PlacementBankStep (Ready)
open PlacementBankTail (count)
open PlacementBranchStart (endArgs buffer prepared)
open PlacementBankClock (Read)
open MakerClock (ptr stamp)
open CollectRows (Book)
open AccountImage (KeyAt)
open PlacementIndividualFrame (Layout)
variable {s t u v w z : SvmState} {p len height ctx prior : Ptr}
    {xs : List SerializedAccSpec} {e : Governance.Env} {rt : StartRule.Runtime}
    {dir : RiskWire.Directory} {map : Nat → RiskWire.Keys}
    {k : Key} {bump : UInt8} {n : Nat}

open PlacementIndividualBank (book Located)
open PlacementMarketMove (Room)
open PlacementSeekMask (Original)

open PlacementIndividualSetup (base state allocated)
open PlacementIndividualAliasBase (Base)
open PlacementIndividualAliasWindow (Window)

open PlacementIndividualRoute (order)
open PlacementIndividualImages (seeds)
open PlacementIndividualAliasFinish (Result)
open PlacementIndividualRequest (Terms)
variable {slot now : Ptr}

section
variable (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e false) (rd : Read s t e)
    (fr : Frame (stamp t) z 96) (space : 4096 ≤ z.stackSp.toNat)
    (key : KeyAt z (buffer (stamp t)) k)
    (ok : order t p len xs (base z) slot now bump (state z p len xs (ptr t)) = .ok prior u)
include h ready rd fr space key ok

/-- On a successful individual order request, the header and all reads
outside the margin vector survive preparation. Each marked witness is
an original account. This implication needs no validated tail. -/
theorem approved (found : rt.find (seeds s p xs) = some (k,bump))
    (dir : RiskWire.Directory) (map : Nat → RiskWire.Keys) :
    let y := rows s p xs
    Terms rt (BankWire.message s p xs len) y.sig y.market y.ma y.exec y.risk y.status y.order
      y.actor.account.key slot now prior ∧
    Result (state z p len xs (ptr t)) u (book s p len (base z) xs e dir map) xs := by
  obtain ⟨initial,addr⟩ := PlacementIndividualAliasSetup.init h ready rd fr (by omega) key dir map
  have images := PlacementIndividualImages.images h ready initial.win.view.frame addr found
  have loc := PlacementIndividualAliasLayout.layout h ready (base z) dir map
  have bound := PlacementIndividualAliasLayout.room h ready
  have level := (PlacementIndividualSetup.alloc (z:=z) (by omega)).2
  exact PlacementIndividualAliasKept.run (book:=book s p len (base z) xs e dir map)
    (slot:=slot) (now:=now) images bound loc initial
    (by change 3840 ≤ (base z).toNat;omega) ok

/-- For the mask alone, instantiate the request reader at the observed
address and bump. The directory, mapping and other services are unused.
This proves nothing about the address chosen by a derivation service. -/
theorem mask : Original xs (u.readU64 (base z+32)) := by
  let observed : StartRule.Runtime :=
    ⟨⟨e.runtime.clearing,fun _ => none,height⟩,fun _ => some (k,bump),e.clock.time,0⟩
  exact (approved h ready rd fr space key ok (rt:=observed) rfl
    (fun _ _ => none) (fun _ => ⟨k,k,k,k⟩)).2.bits

end

/-- The booking check consumes the pre-pricing mask. Consequently a
successful cross order can have no compact duplicates in the tail, even
if the same key would resolve through another slot. -/
theorem original (h : PlacementRawEntry.Runtime s p xs len e)
    (ready : Ready s p xs len height e false) (rd : Read s t e)
    (room : 4984 ≤ s.stackSp.toNat)
    (ok : PlacementBankOrder.branch p len xs false (ptr t) (stamp t) = .ok () u) :
    ∀ j, 10 ≤ j → j < xs.length → (BankTable.descriptor xs j).isDup = false := by
  obtain ⟨z,k,bump,_,fr,key,_,run⟩ :=
    PlacementIndividualCoverage.entered h ready rd (by omega) ok
  have lev := fr.level
  have afterClock := rd.frame.level
  have space : 4096 ≤ z.stackSp.toNat := by omega
  rw [PlacementIndividualRoute.started,bind_ok_iff] at run
  obtain ⟨prior,v,request,posted⟩ := run
  have bits := mask h ready rd fr space key request
  have all := PlacementIndividualCoverage.complete posted
  exact PlacementSeekMask.complete h.bank.wire ready.1.1 ready.2.1.2.2.2.1 bits all

end Program.PlacementIndividualAliasAdmission
