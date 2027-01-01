import AdlPermitParents
import AdlPermitWitnessed
import CreateSignStore

namespace Program.AdlPermitScope
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (field asBytes)
open StartRule (Runtime)
open AdlPermitRule
open AdlPermitWire (Slots headers slots)
open BankSlot (Slot)
variable {s t u v : SvmState} {q : Slots} {b : Bundle} {rt : Runtime}
    {p len : Ptr} {xs : List SerializedAccSpec} {msg : Bytes} {rest : List Row}
open AdlPermitFields (Data Width)
open CollectSequence (bind)
variable {ix now : Ptr}

theorem parse {flag : Bool} (im : BytesAt s ix msg) (sz : msg.length = len.toNat) :
    AdlPermit.decode ix len s = .ok flag t ↔ form msg ∧ flag = named msg ∧ t = s := by
  have min : len ≥ 89 ↔ 89 ≤ msg.length := by rw [ge_iff_le,UInt64.le_iff_toNat_le,sz];rfl
  have full : len ≥ 121 ↔ 121 ≤ msg.length := by rw [ge_iff_le,UInt64.le_iff_toNat_le,sz];rfl
  by_cases size : 89 ≤ msg.length
  · have tag : s.mem (ix+88) = msg[88]'(by omega) := im.data 88 (by omega)
    have value : msg[88]? = some (msg[88]'(by omega)) := List.getElem?_eq_getElem (by omega)
    simp only [AdlPermit.decode,bind_ok_iff,OwnerContext.one,require_ok_iff,pure_ok_iff,
      loadU8,rawLoadU8,SvmStep.ok.injEq,and_assoc,exists_eq_left,
      SvmState.readU8,tag,min,full,form,named,value,Option.some.injEq,
      Bool.or_eq_true,Bool.and_eq_true,decide_eq_true_eq,beq_iff_eq,size,true_and]
    simp
  · simp [AdlPermit.decode,bind_ok_iff,require_ok_iff,min,size,form]

theorem nonzero (raw : Raw) (im : BytesAt s ix msg) (i : Nat) (hi : i+32 ≤ msg.length) :
    Create.nonzero (ix+UInt64.ofNat i) s = .ok (decide (Wire.read msg i 32 ≠ 0)) s := by
  let a := {raw with data:=msg}
  have eq := CreateSignStore.nonzero (AccountImage.asKey (m:=a) im i hi)
  obtain ⟨bound,_⟩ := Output.recover ((msg.drop i).take 32)
  rw [show ((msg.drop i).take 32).length = 32 by simp;omega] at bound
  have k : key a i ≠ 0 ↔ Wire.read msg i 32 ≠ 0 := by
    rw [ne_eq,← BitVec.toNat_inj,key,BitVec.toNat_ofNat,
      Nat.mod_eq_of_lt (show Wire.read a.data i 32 < 2^256 from bound)]
    rfl
  rw [eq]
  simp only [decide_eq_decide.mpr k]

theorem positive (s : SvmState) (p : Ptr) :
    (!(decide (WideMemory.value s p = 0)) &&
      !(decide (2^127 ≤ WideMemory.value s p))) = true ↔ 0 < FundSigned.signed (WideMemory.value s p) := by
  have := WideMemory.size s p
  simp only [Bool.and_eq_true,Bool.not_eq_true',decide_eq_false_iff_not,FundSigned.signed]
  split <;> omega

theorem checked (im : Data s q b) (w : Width b) (ix : BytesAt s q.ix msg)
    (form : form msg) (time : now.toBitVec.toInt = rt.now) :
    AdlPermit.scope q.ix (dataPtr q.role) (dataPtr q.e) (dataPtr q.ip) now s = .ok () t ↔
      scope rt msg b ∧ t = s := by
  have len := form.1
  have := w.role
  have := w.ip
  have := w.e
  have expiry : (s.readU64 (q.ix+48)).toBitVec.toInt = RiskWire.signed msg 48 8 :=
    OwnerDelegate.signedRead (read64 ix 48 (by omega))
  have endAt : (s.readU64 (dataPtr q.role+79)).toBitVec.toInt = RiskWire.signed b.role.raw.data 79 8 :=
    OwnerDelegate.signedRead (read64 im.role.bytes 79 (by omega))
  have limit : Fund.signedLess (s.readU64 (dataPtr q.role+79)) (s.readU64 (q.ix+48)) = false ↔
      RiskWire.signed msg 48 8 ≤ RiskWire.signed b.role.raw.data 79 8 := by
    rw [← Bool.not_eq_true,FundFresh.less,endAt,expiry,Int.not_lt]
  have prior : s.readU64 (dataPtr q.e+166) = word b.e.raw 166 := OwnerRead.wordAt im.e.bytes 166 (by omega)
  have gen : s.readU64 (dataPtr q.e+94) = word b.e.raw 94 := OwnerRead.wordAt im.e.bytes 94 (by omega)
  have pos : s.readU64 (dataPtr q.ip+129) = word b.ip.raw 129 := OwnerRead.wordAt im.ip.bytes 129 (by omega)
  have lots : s.readU64 (dataPtr q.ip+57) = word b.ip.raw 57 := OwnerRead.wordAt im.ip.bytes 57 (by omega)
  have amount : FundSigned.signed (WideMemory.value s (dataPtr q.e+182)) = RiskWire.signed b.e.raw.data 182 16 :=
    FundSigned.decode im.e.bytes 182 (by omega)
  have good := positive s (dataPtr q.e+182)
  rw [amount] at good
  have signer : Create.nonzero (q.ix+16) s = .ok (decide (Wire.read msg 16 32 ≠ 0)) s :=
    nonzero b.e.raw ix 16 (by omega)
  have digest : Create.nonzero (q.ix+56) s = .ok (decide (Wire.read msg 56 32 ≠ 0)) s :=
    nonzero b.e.raw ix 56 (by omega)
  rw [AdlPermit.scope,bind (RouteRule.wordLoad ..),bind signer,bind digest,
    bind (RouteRule.wordLoad ..),bind_ok_iff,OwnerContext.one]
  simp only [require_ok_iff,Bool.and_eq_true,decide_eq_true_eq,FundFresh.less,
    time,expiry,Bool.not_eq_true',limit,and_assoc,exists_and_left,exists_eq_left]
  rw [bind (RouteRule.wordLoad ..),bind (WideOperation.zero ..),bind (WideOperation.sign ..),
    bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..),bind (RouteRule.wordLoad ..)]
  simp only [require_ok_iff,Bool.and_eq_true,beq_iff_eq,bne_iff_ne,prior,pos,gen,lots,and_assoc]
  rw [Bool.and_eq_true] at good
  grind

end Program.AdlPermitScope
