import FlatDefaultDebt
import FlatDefaultData
import SweepFeesEligible
import AdlPermitLive

namespace Program.FlatDefaultEligibility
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
open FlatDefaultData (Data Width)
open FlatDefaultDebt (low high)
open SweepFeesEligible (load readByte requireStep)
open AdlPermitLive (Clock stamp start ptr readClock)
open GovernInput (Frame)
open CollectSequence (bind)
variable {slot : Ptr}

theorem readHalf {α : Type} (s : SvmState) (a i : Ptr) (k : UInt16 → SolanaM α) :
    (loadU16 a i >>= k) s = k (s.readU16 (a+i)) s := rfl

variable (im : Data s q msg b) (w : Width b)
include im w

theorem identityChecked (sel : selected msg) :
    FlatDefaultPlan.identity (dataPtr q.risk) (dataPtr q.ip) (dataPtr q.r) q.ix s = .ok () t ↔
    identity msg b ∧ t = s := by
  have k := w.risk
  have i := w.ip
  have r := w.r
  have form := sel.1
  have id (a : Raw) (p : Ptr) (h : BytesAt s p a.data) (off j : Nat)
      (fit : off+8 ≤ a.data.length) (width : j+8 ≤ msg.length) :
      s.readU64 (p+UInt64.ofNat off) = s.readU64 (q.ix+UInt64.ofNat j) ↔
      (word a off).toNat = Wire.read msg j 8 := by
    rw [OwnerRead.wordAt h off fit,←UInt64.toNat_inj,read64 im.ix j width]
  have risk : s.readU64 (dataPtr q.risk+222) = s.readU64 (q.ix+8) ↔
      (word b.risk.raw 222).toNat = Wire.read msg 8 8 :=
    id _ _ im.risk.bytes 222 8 (by omega) (by omega)
  have gen : s.readU64 (dataPtr q.ip+129) = s.readU64 (q.ix+16) ↔
      (word b.ip.raw 129).toNat = Wire.read msg 16 8 :=
    id _ _ im.ip.bytes 129 16 (by omega) (by omega)
  have seq : s.readU64 (dataPtr q.r+108) = s.readU64 (q.ix+24) ↔
      (word b.r.raw 108).toNat = Wire.read msg 24 8 :=
    id _ _ im.r.bytes 108 24 (by omega) (by omega)
  simp only [FlatDefaultPlan.identity,load,requireStep,require_ok_iff,beq_iff_eq,
    Bool.and_eq_true,risk,gen,seq,identity,and_assoc]

theorem emptyChecked :
    FlatDefaultPlan.empty (dataPtr q.ip) s = .ok () t ↔ empty b ∧ t = s := by
  have i := w.ip
  have a57 : s.readU64 (dataPtr q.ip+57) = word b.ip.raw 57 :=
    OwnerRead.wordAt im.ip.bytes 57 (by omega)
  have a45 : s.readU64 (dataPtr q.ip+45) = word b.ip.raw 45 :=
    OwnerRead.wordAt im.ip.bytes 45 (by omega)
  have a149 : s.readU64 (dataPtr q.ip+149) = word b.ip.raw 149 :=
    OwnerRead.wordAt im.ip.bytes 149 (by omega)
  have a137 : s.readU64 (dataPtr q.ip+137) = word b.ip.raw 137 :=
    OwnerRead.wordAt im.ip.bytes 137 (by omega)
  have a65 : s.readU64 (dataPtr q.ip+65) = word b.ip.raw 65 :=
    OwnerRead.wordAt im.ip.bytes 65 (by omega)
  have a73 : s.readU64 (dataPtr q.ip+73) = word b.ip.raw 73 :=
    OwnerRead.wordAt im.ip.bytes 73 (by omega)
  have a81 : s.readU64 (dataPtr q.ip+81) = word b.ip.raw 81 :=
    OwnerRead.wordAt im.ip.bytes 81 (by omega)
  have a89 : s.readU64 (dataPtr q.ip+89) = word b.ip.raw 89 :=
    OwnerRead.wordAt im.ip.bytes 89 (by omega)
  have pair65 : Wire.read b.ip.raw.data 65 16 = 0 ↔
      word b.ip.raw 65 = 0 ∧ word b.ip.raw 73 = 0 := by
    rw [←FlatDefaultDebt.wide (a:=b.ip.raw) im.ip.bytes 65 (by omega)]
    exact (FlatDefaultDebt.emptyPair ..).symm
  have pair81 : Wire.read b.ip.raw.data 81 16 = 0 ↔
      word b.ip.raw 81 = 0 ∧ word b.ip.raw 89 = 0 := by
    rw [←FlatDefaultDebt.wide (a:=b.ip.raw) im.ip.bytes 81 (by omega)]
    exact (FlatDefaultDebt.emptyPair ..).symm
  simp only [FlatDefaultPlan.empty,load,requireStep,require_ok_iff,Bool.and_eq_true,beq_iff_eq,
    a57,a45,a149,a137,a65,a73,a81,a89,empty,pair65,pair81,and_assoc]
  constructor
  · rintro ⟨q,_,_,h⟩
    exact ⟨q,h⟩
  · rintro ⟨q,c,f,h⟩
    exact ⟨q,by rw [f];decide,by rw [c,f];decide,c,f,h⟩

theorem validChecked :
    FlatDefaultPlan.valid (word b.ip.raw 97) (word b.ip.raw 105)
      (word b.ip.raw 113) (word b.ip.raw 121) s = .ok () t ↔ valid b ∧ t = s := by
  have i := w.ip
  have tr : trading b = ActivateProof.pair (word b.ip.raw 97) (word b.ip.raw 105) := by
    rw [← FundSigned.pair]
    exact (FlatDefaultDebt.pair (a:=b.ip.raw) im.ip.bytes 97 (by omega)).symm
  have fu : funding b = ActivateProof.pair (word b.ip.raw 113) (word b.ip.raw 121) := by
    rw [← FundSigned.pair]
    exact (FlatDefaultDebt.pair (a:=b.ip.raw) im.ip.bytes 113 (by omega)).symm
  simp only [FlatDefaultPlan.valid,require_ok_iff,Bool.and_eq_true,CollectCoefficient.bound,
    valid,tr,fu,and_assoc]

theorem memberChecked :
    FlatDefaultPlan.member (dataPtr q.layout) (dataPtr q.r) s = .ok () t ↔ member b ∧ t = s := by
  have r := w.r
  have l := w.layout
  have a : (s.readU16 (dataPtr q.r+79)).toNat = Wire.read b.r.raw.data 79 2 :=
    OwnerRead.read16 im.r.bytes 79 (by omega)
  have z : (s.readU16 (dataPtr q.layout+54)).toNat = Wire.read b.layout.raw.data 54 2 :=
    OwnerRead.read16 im.layout.bytes 54 (by omega)
  have k : s.mem (dataPtr q.r+81) = byte b.r.raw 81 := AccountImage.asByte im.r.bytes 81 (by omega)
  have n : s.readU64 (dataPtr q.r+92) = word b.r.raw 92 := OwnerRead.wordAt im.r.bytes 92 (by omega)
  have g : s.readU64 (dataPtr q.r+100) = word b.r.raw 100 := OwnerRead.wordAt im.r.bytes 100 (by omega)
  simp only [FlatDefaultPlan.member,readByte,readHalf,load,require_ok_iff,Bool.and_eq_true,
    Bool.or_eq_true,beq_iff_eq,decide_eq_true_eq,UInt16.lt_iff_toNat_lt,a,z,k,n,g,member,and_assoc]

theorem currentChecked (h : Clock s rt slot) (room : 40 < s.stackSp.toNat) :
    FlatDefaultPlan.current (dataPtr q.st) (dataPtr q.risk) s = .ok () t ↔
    TradeDecision.outcome b.st.raw b.risk.raw slot.toNat rt.now = none ∧ t = stamp s := by
  obtain ⟨call,frame,values⟩ := readClock h room
  have atSlot : (stamp s).readU64 (ptr s) = slot := UInt64.toNat_inj.mp values.slot
  have now : ((stamp s).readU64 (ptr s+32)).toBitVec.toInt = rt.now := values.now
  have data := im.later frame
  rw [FlatDefaultPlan.current,bind (show stackAlloc 40 s = .ok (ptr s) (start s) by rfl),bind call,
    bind (show Owner.check (0 == (0:Ptr)) (stamp s) = .ok () (stamp s) by rfl),
    bind (show loadU64 (ptr s) 0 (stamp s) = .ok slot (stamp s) by
      simp only [loadU64,rawLoadU64,UInt64.add_zero,atSlot]),
    bind (RouteRule.wordLoad ..),AdlPermitPrefix.accepted data.st.bytes w.st data.risk.bytes w.risk,now]

end Program.FlatDefaultEligibility
