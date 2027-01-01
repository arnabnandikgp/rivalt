import FlatDefaultSigned

namespace Program.FlatDefaultPrefix
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open FlatDefaultRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open FlatDefaultWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open GovernInput (Frame)
open StartInput (Input)
open BankWire (message)
open FlatDefaultInput (Images identify)
open FlatDefaultData (Data Width)
open FlatDefaultSpace (Space)
open FlatDefaultWire (init run enter)
open AdlPermitLive (Clock stamp)
open GovernProof (Success)
variable {slot : Ptr} {ev : List Bytes}

open FlatDefaultDecision (rowsOf projected)
open FlatDefaultBank (Bank Prepared checked start planned)
open FlatDefaultRun (receipt)
open FlatDefaultEffect (Written)
open FlatDefaultRights (Conserved)
open FlatDefaultData (width)

open FlatDefaultDebt (low high)
open FlatDefaultReserve (finish atom returned)
open FlatDefaultOffer (plan check move close)
open FlatDefaultEligibility (identityChecked emptyChecked validChecked memberChecked currentChecked)
open CollectSequence (bind)
open SweepFeesEligible (load)

theorem eligible (im : Data s q msg b) (w : Width b) (sel : selected msg)
    (clock : Clock s rt slot) (room : 40 < s.stackSp.toNat) (ok : flat rt slot msg b) :
    run q s = plan q (low b) (high b) (stamp s) := by
  have a97 : s.readU64 (dataPtr q.ip+97) = word b.ip.raw 97 :=
    OwnerRead.wordAt im.ip.bytes 97 (by have := w.ip;omega)
  have a105 : s.readU64 (dataPtr q.ip+105) = word b.ip.raw 105 :=
    OwnerRead.wordAt im.ip.bytes 105 (by have := w.ip;omega)
  have a113 : s.readU64 (dataPtr q.ip+113) = word b.ip.raw 113 :=
    OwnerRead.wordAt im.ip.bytes 113 (by have := w.ip;omega)
  have a121 : s.readU64 (dataPtr q.ip+121) = word b.ip.raw 121 :=
    OwnerRead.wordAt im.ip.bytes 121 (by have := w.ip;omega)
  obtain ⟨i,empty,valid,member,current⟩ := ok
  rw [FlatDefaultOffer.parts,bind ((identityChecked im w sel).mpr ⟨i,rfl⟩),
    bind ((emptyChecked im w).mpr ⟨empty,rfl⟩),load,a97,load,a105,load,a113,load,a121,FlatDefaultOffer.check,
    bind ((validChecked im w).mpr ⟨valid,rfl⟩),bind ((memberChecked im w).mpr ⟨member,rfl⟩),
    bind ((currentChecked im w clock room).mpr ⟨current,rfl⟩)]
  rfl

theorem funded (im : Data s q msg b) (w : Width b) (valid : valid b) (acc : accounting b) :
    plan q (low b) (high b) s = finish q b s := by
  obtain ⟨debt,prior,small,ok,fits⟩ := acc
  have enc := FlatDefaultDebt.encodedDebt im.ip.bytes w.ip
  have joined := FlatDefaultDebt.exactDebt enc valid debt
  have size := FlatDefaultDebt.atomCount joined small
  obtain ⟨left,right⟩ := FlatDefaultReserve.amounts im w joined small fits
  have total : (UInt64.ofNat (allocated b)).toNat = allocated b := by
    rw [UInt64.toNat_ofNat',Nat.mod_eq_of_lt (Nat.lt_of_le_of_lt prior.2.2.1 (by decide : cap < 2^64))]
  have d : SolanaM.require (FlatDefaultDebt.deficit (low b) (high b)) 6033 s = .ok () s :=
    (require_ok_iff ..).mpr ⟨(FlatDefaultDebt.positive enc valid).mpr debt,rfl⟩
  have limit : SolanaM.require (FlatDefaultPlan.limited (low b) (high b)) 6037 s = .ok () s :=
    (require_ok_iff ..).mpr ⟨(FlatDefaultDebt.capDebt joined).mpr small,rfl⟩
  rw [plan,bind d,bind ((FlatDefaultBacking.backingChecked im w).mpr ⟨prior,total,rfl⟩),bind limit,
    bind ((FlatDefaultReserve.charged im w size).mpr ⟨ok,rfl,rfl⟩),
    bind ((FlatDefaultCapacity.capacityChecked im w size ok).mpr ⟨fits,rfl⟩),load,
    left,right,FlatDefaultReserve.asWord size]
  rfl

theorem reached (h : Bank s p len xs rt b.list) (sel : selected (message s p xs len))
    (op : init (slots p len xs) s = .ok () t)
    (flat : flat rt s.slot (message s p xs len) b) (acc : accounting b) :
    FlatDefault.entry p s = finish (slots p len xs) b (stamp t) := by
  have ready := checked h sel op
  have wide := width ready.accepted.2.1
  have count := FlatDefaultInput.count h.wire
  have size : 32 ≤ len := by
    have x := sel.1
    rw [show (message s p xs len).length = len.toNat from BankWire.length ..] at x
    exact UInt64.le_iff_toNat_le.mpr x
  have tag : FlatDefaultWire.Selector s p xs len := sel.2
  rw [FlatDefaultWire.decode h.wire.bank,ite_eq_left tag,ite_eq_left (Nat.le_of_eq count.symm),
    ite_eq_left size,ite_eq_left count,FlatDefaultWire.parsed h.wire.bank count,
    FlatDefaultWire.route,bind op,eligible ready.prior wide sel ready.time ready.room flat,
    funded ready.data wide flat.2.2.1 acc]

end Program.FlatDefaultPrefix
