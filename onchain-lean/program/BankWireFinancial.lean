import BankWireReentry

namespace Program.BankWireFinancial
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankPair BankWire BankCalls
variable {xs : List SerializedAccSpec} {r : Runtime} {keys : Nat → Key}
    {a d : SerializedAccSpec} {q width : Ptr} {o m : Raw} {data : Bytes}
    (wire : ValidSerializedInput s p [a,d] len)
    (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat)
open BankWirePair OwnerAdmission
variable (h : Context s p a d len r) (link : Invocation s p a d len r)
    (init : OwnerPair.Initialized r (first s p a d) (second s p a d))
open BankWireSupport BankPolicy BankFault OwnerFault
open scoped Classical

include h init in
theorem retirement (orig : a.isDup = false ∧ d.isDup = false) (sz : d.dataLen.toNat = 1698)
    (size : 8 ≤ len) (tag : (message s p [a,d] len).take 8 = OwnerRetire.closeTag) :
    let m := second s p a d
    Report s (OwnerWire.entry p s)
      (if OwnerContract.Active r (first s p a d) m then
        if empty m then if room m then none else some (.custom 6010)
        else some (.custom 6012)
      else some (.custom 6005)) := by
  have path := closePath h size tag
  rw [path.1]
  exact report (path.2 (invocation h orig.1 orig.2 sz) init) BankFault.retirement

include h init in
theorem delegation (orig : a.isDup = false ∧ d.isDup = false) (sz : d.dataLen.toNat = 1698)
    (size : 49 ≤ len) (tag : (message s p [a,d] len).take 8 = OwnerGrant.tag) :
    let m := second s p a d
    let v := BankMandate.decodeAt ((message s p [a,d] len).take 49) 8
    Report s (OwnerWire.entry p s)
      (if OwnerContract.Active r (first s p a d) m then
        if BankMandate.legitimate v m (clock s).time then
          if room m then none else some (.custom 6010)
        else some (.custom 6001)
      else some (.custom 6005)) := by
  have path := grantPath h size tag
  rw [path.1]
  apply report (path.2 (invocation h orig.1 orig.2 sz) init)
  exact order (by rw [List.take_take,show min 8 49 = 8 by decide,tag])
    (by rw [List.length_take,message,length];exact Nat.min_eq_left (UInt64.le_iff_toNat_le.mp size))

theorem next {next : SvmState} {q n : Ptr} {x y : SerializedAccSpec} {r' : Runtime}
    (effect : BankRetireEffect.Effect s t p a d len r)
    (ctx : Context next q x y n r') (transfer : second next q x y = second t p a d) :
    Refused next q := by
  apply BankWireReentry.inactive ctx
  rw [transfer]
  exact effect.disabled.1

end Program.BankWireFinancial
