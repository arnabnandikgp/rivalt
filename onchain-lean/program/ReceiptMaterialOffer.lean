import ReceiptMaterialMember
import ReceiptMaterialAdmit

namespace Program.ReceiptMaterialOffer
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open ReceiptMaterialRule
variable {s t u v : SvmState} {p len pid ix tag size n : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {b : Bundle}
open ReceiptMaterialWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open ReceiptMaterialData (Data Width)
open ReceiptFinalWords (Pair)
open ReceiptFinalFields (Field piece readFour)
open ReceiptFinalHistorical
open ReceiptFinalMath
open ReceiptFinalInterval (byQty)
open SweepFeesEligible (load readByte requireStep)
open CollectSequence (bind)
open LaneEndSigns (wordNat)
open WideDivide (pack)
variable {x y z : Pair}
open ReceiptMaterialExposure
open ReceiptMaterialCash (amountWord dustWord wholeNat dustNat wholeLimit)
open FlatDefaultLimits (sequence)
open FlatDefaultRule (advances)
open SweepFeesMath (plus minus)

open ReceiptMaterialCash (recovered amountOf)
open ReceiptMaterialMember (gate)

def finish (s : SvmState) (q : Slots) (b : Bundle) :=
  ReceiptMaterial.issue q.ma q.ip q.ex q.l q.r q.g q.res q.count (amountWord b)
    (dustWord b) (quantity s q) (weightPair s q) (balancePair s q) (marked s q)

def decideMember (s : SvmState) (q : Slots) : SolanaM Unit := do
  gate s q
  ReceiptMaterialPlan.progress (dataPtr q.r) (dataPtr q.g) (marked s q)

def route (s : SvmState) (q : Slots) : SolanaM Unit := do
  ReceiptFinalInterval.active (dataPtr q.r) (dataPtr q.g)
  decideMember s q
  let old ← ReceiptMaterialPlan.prior (dataPtr q.res) q.count
  let x := marked s q
  ReceiptMaterial.issue q.ma q.ip q.ex q.l q.r q.g q.res q.count
    (ReceiptFinalPlan.refund (ReceiptMaterialPlan.credit x) old)
    (ReceiptFinalPlan.carry (ReceiptMaterialPlan.credit x) old)
    (quantity s q) (weightPair s q) (balancePair s q) x

theorem reset (s : SvmState) (q : Slots) :
    ReceiptFinalInterval.active (dataPtr q.r) (dataPtr q.g) s = .ok () s →
    gate s q s = .ok () s →
    ReceiptMaterialWire.run q s = route s q s := by
  intro a c
  rw [ReceiptMaterialWire.run,ReceiptMaterial.settle,bind a,load,
      bind (show ReceiptMaterialPlan.funds (dataPtr q.ip) s = .ok (balancePair s q) s by rfl),
      bind (show ReceiptMaterialPlan.weight (dataPtr q.ip) (balancePair s q) s =
        .ok (weightPair s q) s by rfl)]
  rw [route,bind a,decideMember,GovernRole.assoc,bind c]
  change (gate s q >>= fun _ => do
    let x ← ReceiptMaterialPlan.valuation (dataPtr q.r) (quantity s q) (weightPair s q)
    ReceiptMaterialPlan.progress (dataPtr q.r) (dataPtr q.g) x
    let old ← ReceiptMaterialPlan.prior (dataPtr q.res) q.count
    ReceiptMaterial.issue q.ma q.ip q.ex q.l q.r q.g q.res q.count
      (ReceiptFinalPlan.refund (ReceiptMaterialPlan.credit x) old)
      (ReceiptFinalPlan.carry (ReceiptMaterialPlan.credit x) old)
      (quantity s q) (weightPair s q) (balancePair s q) x : SolanaM Unit) s = _
  rw [bind c,bind (show ReceiptMaterialPlan.valuation (dataPtr q.r) (quantity s q) (weightPair s q) s =
        .ok (marked s q) s by rfl)]

theorem initial (im : Data s q msg b) (w : Width b) (ok : valid b)
    (op : ReceiptMaterialWire.run q s = .ok () t) : active b.r b.g ∧ member b := by
  have h : Field s (dataPtr q.r) b.r 370 := ⟨im.r.bytes,w.r⟩
  have k : Field s (dataPtr q.g) b.g 103 := ⟨im.g.bytes,w.g⟩
  rw [ReceiptMaterialWire.run,ReceiptMaterial.settle,bind_ok_iff,OwnerContext.one] at op
  obtain ⟨u,start,rest⟩ := op
  obtain ⟨yes,eq⟩ := (ReceiptFinalResume.checked h k).mp start
  subst u
  rw [load,bind (show ReceiptMaterialPlan.funds (dataPtr q.ip) s = .ok (balancePair s q) s by rfl),
      bind (show ReceiptMaterialPlan.weight (dataPtr q.ip) (balancePair s q) s =
        .ok (weightPair s q) s by rfl),bind_ok_iff,OwnerContext.one] at rest
  obtain ⟨_,entry,_⟩ := rest
  exact ⟨yes,((ReceiptMaterialMember.checked im w ok yes).mp entry).1⟩

theorem checked (im : Data s q msg b) (w : Width b) (ok : valid b) (yes : tail rt b) :
    ReceiptMaterialWire.run q s = .ok () t ↔
      allowed b ∧ retained b ∧ finish s q b s = .ok () t := by
  have h : Field s (dataPtr q.r) b.r 370 := ⟨im.r.bytes,w.r⟩
  have k : Field s (dataPtr q.g) b.g 103 := ⟨im.g.bytes,w.g⟩
  have proof (a : active b.r b.g) (m : member b) :
      ReceiptMaterialWire.run q s = .ok () t ↔
      progressOK b ∧ retained b ∧ finish s q b s = .ok () t := by
    have act := (ReceiptFinalResume.checked h k).mpr ⟨a,rfl⟩
    have inside := (ReceiptMaterialMember.checked im w ok a).mpr ⟨m,rfl⟩
    have args := ReceiptMaterialProgress.args im w ok a
    rw [reset s q act inside,route,bind act,decideMember,GovernRole.assoc,bind inside,
        bind_ok_iff,OwnerContext.one]
    constructor
    · rintro ⟨_,step,z⟩
      obtain ⟨pc,rfl⟩ := (ReceiptMaterialProgress.checked im w ok a).mp step
      obtain ⟨old,_,rd,last⟩ := (bind_ok_iff ..).mp z
      obtain ⟨ret,oldEq,rfl⟩ := (recovered im yes).mp rd
      obtain ⟨n,d⟩ := amountOf _ _ ⟨a,m,pc⟩ ret args.paid oldEq
      rw [n,d] at last
      exact ⟨pc,ret,last⟩
    · rintro ⟨pc,ret,last⟩
      have rd := ReceiptMaterialCash.received im yes ret
      obtain ⟨n,d⟩ := amountOf _ _ ⟨a,m,pc⟩ ret args.paid ((recovered im yes).mp rd).2.1
      refine ⟨s,(ReceiptMaterialProgress.checked im w ok a).mpr ⟨pc,rfl⟩,?_⟩
      rw [bind rd,n,d];exact last
  constructor
  · intro op
    obtain ⟨a,m⟩ := initial im w ok op
    obtain ⟨pc,rest⟩ := (proof a m).mp op
    exact ⟨⟨a,m,pc⟩,rest⟩
  · rintro ⟨⟨a,m,pc⟩,rest⟩
    exact (proof a m).mpr ⟨pc,rest⟩

end Program.ReceiptMaterialOffer
