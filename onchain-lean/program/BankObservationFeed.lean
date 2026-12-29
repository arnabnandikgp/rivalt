import BankObservationFunding

namespace Program.BankObservationFeed
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage
open OwnerEvents GovernInput GovernCheck BankWire BankTable BankAuthority ObserveMarkRoute
variable {s t u v : SvmState} {p len : Ptr} {xs : List SerializedAccSpec}
    {e : Env} {lookup : Derive} {i j n used : Nat}
open BankObserved OwnerScratch GovernLookup
variable {q pid d m st a code : Ptr} {profile : UInt8} {keys : Nat → Key}

theorem inspected (ok : ObserveFeed.inspect m q s = .ok () t) :
    s.mem q = ABI.nonDupMarker ∧ s.readU64 (q+ABI.accDataLenOffset) = 102 := by
  simp [ObserveFeed.inspect,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
    requireKeyEq_ok_iff,AccountView.isExecutable,AccountView.isWritable,AccountView.dataLen,
    require_ok_iff,and_assoc] at ok
  exact ⟨ok.1,by obtain ⟨_,_,_,_,_,_,_,_,size,_⟩ := ok;exact size⟩

structure Feed (xs : List SerializedAccSpec) (i : Nat) : Prop where
  original : (descriptor xs i).isDup = false
  width : (descriptor xs i).dataLen.toNat = 102

theorem feed (h : BankObserved.Input s p xs len) (idx : i < xs.length) (f : Frame s t used)
    (ok : refresh (slots p xs i len) (ptr s) t = .ok () u) : Feed xs i := by
  unfold refresh at ok
  rw [ObserveRefresh.parts,bind_ok_iff,OwnerContext.one] at ok
  obtain ⟨_,front,_⟩ := ok
  rw [ObserveFeed.parts,bind_ok_iff,OwnerContext.one] at front
  obtain ⟨_,head,_⟩ := front
  obtain ⟨marker,size⟩ := inspected head
  have first := BankDescriptor.original h idx f marker
  have view := BankLayout.slot h.wire (BankTable.member idx) first
  have hi := view.2.1
  have endAt := view.2.2.2.2
  have full := BankFrame.header view.1 first
    (fun x low _ => f.keep x (Nat.le_trans h.low (Nat.le_trans hi low))) (by omega)
  rw [ValidAccSlot,ite_eq_right (by simp [first])] at full
  exact ⟨first,congrArg UInt64.toNat (full.2.2.2.2.2.2.2.1.symm.trans size)⟩

end Program.BankObservationFeed
