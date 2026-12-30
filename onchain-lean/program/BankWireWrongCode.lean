import BankWireFinancial

namespace Program.BankWireWrongCode
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankWire BankFault OwnerErrors OwnerAdmission
variable {xs : List SerializedAccSpec} {a d : SerializedAccSpec} {r : Runtime}
open scoped Classical

theorem order {x y pid : Ptr} {o m : Raw}
    (view : OwnerMargin.View s x y pid r o m) (init : OwnerMargin.Initialized r o m)
    (marker : s.mem x = ABI.nonDupMarker)
    (signed : s.readU8 (x+ABI.accIsSignerOffset) ≠ 0) :
    Report s (OwnerWire.extra x y pid true s)
      (if OwnerContract.Active r o m then some (.custom 6000) else some (.custom 6005)) := by
  have unique := (requireNonDup_ok_iff _ Err.invalidAccountData s s).mpr ⟨marker,rfl⟩
  have auth := (requireSigner_ok_iff _ Err.missingRequiredSignature s s).mpr ⟨signed,rfl⟩
  obtain ⟨t,ready,_,result⟩ := OwnerMargin.prepared view init 6005
  have matched := BankWireHeader.agrees (OwnerMargin.header view init)
  refine ⟨BankWireWrong.silent _ _ _ _ s,?_⟩
  by_cases active : OwnerContract.Active r o m <;>
    simp only [OwnerWire.extra,Bind.bind,SolanaM.bind,unique,auth,matched,result,OwnerContract.active_iff,
      active,SolanaM.require,SolanaM.pure,ite_true,ite_false] <;>
    exact ⟨rfl,fun _ => ⟨rfl,by simp [GovernProof.Success,SolanaM.fail]⟩⟩

theorem code (valid : ValidSerializedInput s p xs len) (many : 2 < xs.length)
    (size : 8 ≤ len) (selected : (message s p xs len).take 8 = OwnerRetire.closeTag ∨
      (message s p xs len).take 8 = OwnerGrant.tag ∧ 49 ≤ len)
    (x : xs[0]? = some a) (y : xs[1]? = some d) (first : a.isDup = false) (second : d.isDup = false)
    (sz : d.dataLen.toNat = 1698) (pid : program s p xs len = r.clearing)
    (aligned : OwnerClock.Aligned s)
    (service : r.derive (parentSeed (raw s (accPtr p xs 0) a) (raw s (accPtr p xs 1) d))
        (byte (raw s (accPtr p xs 1) d) 9) =
      Address.margin s (accPtr p xs 0) (accPtr p xs 1) (OwnerPair.program p xs len))
    (init : OwnerMargin.Initialized r (raw s (accPtr p xs 0) a) (raw s (accPtr p xs 1) d)) :
    Report s (OwnerWire.entry p s)
      (if OwnerContract.Active r (raw s (accPtr p xs 0) a) (raw s (accPtr p xs 1) d)
       then some (.custom 6000) else some (.custom 6005)) := by
  rw [BankWireExtra.route valid many size selected]
  have low := aligned.below
  have space := aligned.space
  obtain ⟨owner,_⟩ := BankSlot.setup valid low x first
  obtain ⟨ma,_⟩ := BankSlot.setup valid low y second
  obtain ⟨_,_,clearing⟩ := BankLayout.instruction valid low
  rw [pid] at clearing
  exact order ⟨(length s _ d.dataLen.toNat).trans sz,ma.data,by omega,Nat.le_trans low ma.high,
      ma.writable,clearing,owner.info.address.bytes.data,ma.info,service⟩ init
    owner.info.marker (owner.signer.mpr init.signed)

end Program.BankWireWrongCode
