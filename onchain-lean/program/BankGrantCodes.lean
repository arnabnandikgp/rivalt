import BankGrantComplete

namespace Program.BankGrantCodes
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankPair BankCalls BankWirePair BankWireSupport BankOwnerNames BankMandate
variable {xs : List SerializedAccSpec} {r : Runtime} {keys : Nat → Key}
    {a d : SerializedAccSpec} (env : BankOwner.Environment s p xs len r)
    (serial : BankAlias.Canonical xs keys)
    (size : 8 ≤ len) (tag : (message s p xs len).take 8 = OwnerGrant.tag)
open BankWireFramework

include size tag in
theorem earlyCode {e : Ptr} (valid : ValidSerializedInput s p xs len)
    (low : s.stackSp.toNat ≤ ACC_MEM_LO.toNat)
    (error : (if xs.length < 2 then some Err.notEnoughAccountKeys
      else firstError s (accPtr p xs 0) (accPtr p xs 1) (OwnerPair.program p xs len)) = some e) :
    OwnerWire.entry p s = .err e s := by
  split at error
  · rename_i short
    cases error
    exact BankWirePair.other valid short
  rename_i enough
  by_cases count : xs.length = 2
  · obtain ⟨a,d,rfl⟩ := BankOwner.two count
    by_cases full : 49 ≤ len
    · rw [BankWirePair.grant valid low full tag]
      exact pair _ _ error
    rw [BankGrantShort.truncated valid low size full tag]
    exact pair _ _ error
  rw [BankWireExtra.inspect valid (by omega) size (.inr ⟨tag,rfl⟩)]
  exact extra _ error

theorem shortPair (h : Context s p a d len r) (size : 8 ≤ len)
    (tag : (message s p [a,d] len).take 8 = OwnerGrant.tag)
    (short : ¬ 49 ≤ len) (link : Invocation s p a d len r)
    (init : OwnerPair.Initialized r (first s p a d) (second s p a d)) :
    ∃ u, OwnerWire.entry p s = .err
      (if Venue.Owner.margin r (first s p a d) (second s p a d)
        then Err.invalidInstructionData else 6005) u ∧ traceOf u = traceOf s := by
  rw [BankGrantShort.truncated h.wire h.aligned.below size short tag]
  obtain ⟨t,ready,step⟩ := BankWirePrepared.prepared link init 0
  refine ⟨t,?_,ready.trace⟩
  rw [step]
  cases Venue.Owner.margin r (first s p a d) (second s p a d) <;> rfl

theorem shortExtra {x y pid : Ptr} {o m : Raw}
    (view : OwnerMargin.View s x y pid r o m) (init : OwnerMargin.Initialized r o m)
    (marker : s.mem x = ABI.nonDupMarker)
    (signed : s.readU8 (x+ABI.accIsSignerOffset) ≠ 0) :
    ∃ u, OwnerWire.extra x y pid false s = .err
      (if Venue.Owner.margin r o m then Err.invalidInstructionData else 6005) u ∧
      traceOf u = traceOf s := by
  have unique := (requireNonDup_ok_iff _ Err.invalidAccountData s s).mpr ⟨marker,rfl⟩
  have auth := (requireSigner_ok_iff _ Err.missingRequiredSignature s s).mpr ⟨signed,rfl⟩
  obtain ⟨t,ready,_,result⟩ := OwnerMargin.prepared view init 6005
  have matched := BankWireHeader.agrees (OwnerMargin.header view init)
  refine ⟨t,?_,ready.trace⟩
  simp only [OwnerWire.extra,Bind.bind,SolanaM.bind,unique,auth,matched,result]
  cases Venue.Owner.margin r o m <;> rfl

open OwnerAdmission

theorem shortMany (valid : ValidSerializedInput s p xs len) (many : 2 < xs.length)
    (size : 8 ≤ len) (short : ¬ 49 ≤ len)
    (tag : (message s p xs len).take 8 = OwnerGrant.tag)
    (x : xs[0]? = some a) (y : xs[1]? = some d) (first : a.isDup = false) (second : d.isDup = false)
    (sz : d.dataLen.toNat = 1698) (pid : program s p xs len = r.clearing)
    (aligned : OwnerClock.Aligned s)
    (service : r.derive (parentSeed (raw s (accPtr p xs 0) a) (raw s (accPtr p xs 1) d))
        (byte (raw s (accPtr p xs 1) d) 9) =
      Address.margin s (accPtr p xs 0) (accPtr p xs 1) (OwnerPair.program p xs len))
    (init : OwnerMargin.Initialized r (raw s (accPtr p xs 0) a) (raw s (accPtr p xs 1) d)) :
    ∃ u, OwnerWire.entry p s = .err
      (if Venue.Owner.margin r (raw s (accPtr p xs 0) a) (raw s (accPtr p xs 1) d)
       then Err.invalidInstructionData else 6005) u ∧ traceOf u = traceOf s := by
  rw [BankWireExtra.inspect valid many size (.inr ⟨tag,(decide_eq_false short).symm⟩)]
  have low := aligned.below
  have space := aligned.space
  obtain ⟨owner,_⟩ := BankSlot.setup valid low x first
  obtain ⟨ma,_⟩ := BankSlot.setup valid low y second
  obtain ⟨_,_,clearing⟩ := BankLayout.instruction valid low
  rw [pid] at clearing
  exact shortExtra ⟨(length s _ d.dataLen.toNat).trans sz,ma.data,by omega,Nat.le_trans low ma.high,
      ma.writable,clearing,owner.info.address.bytes.data,ma.info,service⟩ init
    owner.info.marker (owner.signer.mpr init.signed)

end Program.BankGrantCodes
