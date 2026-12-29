import BankCashCheck

namespace Program.BankCashToken
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open Governance BankTable BankObserved GovernInput CashAccountsRead CashDecoded
variable {s t u post : SvmState} {p len code : Ptr} {xs : List SerializedAccSpec}
    {r : Runtime} {keys : Nat → Key} {i j k used : Nat} {w : Bool} {x : Slots} {y : Rows}

open BankCashWire
variable {n cursor : Ptr}
open OwnerScratch
variable {q pid d o : Ptr}

variable {tok mint auth : Ptr}

theorem classic (ok : Cash.classic tok mint s = .ok () t) :
    s.mem tok = ABI.nonDupMarker ∧ s.mem mint = ABI.nonDupMarker ∧
    s.readU64 (mint+ABI.accDataLenOffset) = 82 ∧ t = s := by
  rw [Cash.classic,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨_,h,rest⟩ := ok
  obtain ⟨mark,rfl⟩ := (requireNonDup_ok_iff ..).mp h
  rw [bind_ok_iff,OwnerContext.one] at rest
  obtain ⟨_,program,rest⟩ := rest
  obtain ⟨rfl,_⟩ := CPI.checkTokenProg_sound _ _ _ program
  simp only [OwnerContext.one,loadU8,rawLoadU8,rawLoadU64,SvmStep.ok.injEq,
    beq_iff_eq,pure_ok_iff,Owner.check,bind_ok_iff,require_ok_iff,requireNonDup_ok_iff,requireKeyEq_ok_iff,
    AccountView.isExecutable,AccountView.dataLen] at rest
  refine ⟨mark,?_⟩
  grind

theorem token (ok : Cash.tokenRecord q tok mint auth s = .ok () t) :
    s.mem q = ABI.nonDupMarker ∧ s.readU64 (q+ABI.accDataLenOffset) = 165 ∧ t = s := by
  simp only [OwnerContext.one,loadU8,rawLoadU8,rawLoadU64,SvmStep.ok.injEq,
    beq_iff_eq,Cash.tokenRecord,Owner.check,bind_ok_iff,require_ok_iff,requireNonDup_ok_iff,
    requireWritable_ok_iff,requireKeyEq_ok_iff,AccountView.dataLen] at ok
  grind

structure Original (xs : List SerializedAccSpec) (i n : Nat) : Prop where
  orig : (descriptor xs i).isDup = false
  size : (descriptor xs i).dataLen.toNat = n

theorem original (h : BankObserved.Input s p xs len) (idx : i < xs.length) (f : Frame s t used)
    (mark : t.mem (accPtr p xs i) = ABI.nonDupMarker)
    (size : t.readU64 (accPtr p xs i+ABI.accDataLenOffset) = n) :
    Original xs i n.toNat := by
  have orig := BankDescriptor.original h idx f mark
  have info := (BankSetupFresh.view h f idx orig).info
  exact ⟨orig,congrArg UInt64.toNat
    ((OwnerAdmission.readLength info (descriptor xs i).dataLen BankTable.size).symm.trans size)⟩

structure Fields (xs : List SerializedAccSpec) : Prop where
  mint : Original xs 4 82
  signer : (descriptor xs 5).isDup = false
  vault : Original xs 6 165
  wallet : Original xs 7 165
  program : (descriptor xs 8).isDup = false

theorem checked (h : BankObserved.Input s p xs len) (cnt : 9 ≤ xs.length) (f : Frame s t used)
    (ok : Cash.classic (accPtr p xs 8) (accPtr p xs 4) t = .ok () u)
    (pay : checkTokens (layout p xs len) u = .ok () post)
    {z : SvmState} (look : CashAccountsRead.keys (layout p xs len) post = .ok () z) :
    Fields xs := by
  obtain ⟨a,m,ms,rfl⟩ := classic ok
  rw [checkTokens,bind_ok_iff,OwnerContext.one] at pay
  obtain ⟨_,v,w⟩ := pay
  obtain ⟨vm,vs,rfl⟩ := token v
  obtain ⟨wm,ws,rfl⟩ := token w
  rw [CashAccountsRead.keys,Cash.vaultKeys,bind_ok_iff,OwnerContext.one] at look
  obtain ⟨_,auth,_⟩ := look
  exact ⟨original h (by omega : 4 < xs.length) f m ms,
    BankDescriptor.original h (by omega) f ((requireNonDup_ok_iff ..).mp auth).1,
    original h (by omega : 6 < xs.length) f vm vs,
    original h (by omega : 7 < xs.length) f wm ws,BankDescriptor.original h (by omega) f a⟩

end Program.BankCashToken
