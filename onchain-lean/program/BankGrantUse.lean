import BankUse

namespace Program.BankGrantUse
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open BankPair BankCalls BankMandate
variable {a d : SerializedAccSpec} {r : Runtime} {m o out : Raw} {who : Key}
    {time : Int} {bit : UInt8} {seq : UInt64}

open BankUse
variable {v : Mandate}

structure Applied (m out : Raw) (v : Mandate) : Prop where
  openM : byte out 82 = 0
  owner : key out 42 = key m 42
  kind : byte out 79 = byte m 79
  revision : (word out 101).toNat = (word m 101).toNat+1
  copied : decodeAt out.data 109 = v

theorem applied (h : Context s p a d 49 r)
    (tag : (message s p [a,d] 49).take 8 = OwnerGrant.tag)
    (ok : Owner.entry p s = .ok () t) :
    Applied (second s p a d) (second t p a d) (decodeAt (message s p [a,d] 49) 8) := by
  obtain ⟨one,two,size,act,_⟩ := BankCalls.committed h ok
  have link := invocation h one two size
  obtain ⟨_,_,rev,same,_,copy,_⟩ := BankReadback.delegation (now := clock s) link tag rfl ok
  refine ⟨?_,?_,?_,rev,fields copy⟩
  · exact (congrArg UInt8.ofNat (prefixRead same (i := 82) (n := 1) (by decide))).trans
      (BankUse.owner act).2.1
  · exact congrArg (BitVec.ofNat 256) (prefixRead same (i := 42) (n := 32) (by decide))
  · exact congrArg UInt8.ofNat (prefixRead same (i := 79) (n := 1) (by decide))

variable (h : Applied m out v)
include h

theorem authority :
    permitted out who time bit = true ↔ who = key m 42 ∨ active v who time bit := by
  simp only [BankUse.authorized,h.openM,h.owner,h.copied,true_and]

theorem signed :
    route out who time seq = true ↔ seq.toNat = (word m 101).toNat+1 ∧
      (who = key m 42 ∨ active v who time (if byte m 79 == 1 then 8 else 1)) := by
  rw [route,Bool.and_eq_true,beq_iff_eq,h.kind,authority h,← h.revision,UInt64.toNat_inj]

theorem standing :
    openOrder out who time = true ↔
      byte m 79 = 0 ∧ (who = key m 42 ∨ active v who time 1) := by
  rw [openOrder,Bool.and_eq_true,beq_iff_eq,h.kind,authority h]

theorem payout (height : Nat) :
    requestProfit out who time height = true ↔
      height = 1 ∧ (who = key m 42 ∨ active v who time 4) := by
  rw [requestProfit,Bool.and_eq_true,beq_iff_eq,authority h]

theorem oldSequence : route out who time (word m 101) = false := by
  apply Bool.eq_false_iff.mpr
  intro yes
  have := ((signed h).mp yes).1
  omega

end Program.BankGrantUse
