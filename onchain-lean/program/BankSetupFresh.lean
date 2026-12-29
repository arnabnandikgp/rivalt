import BankSetupTable

namespace Program.BankSetupFresh
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}
open BankSetupTable

/- Use only the three input slots that fresh actually inspects. This
also covers calls where a later, unrelated account is duplicated. -/
structure View (s t : SvmState) (p : Ptr) (xs : List SerializedAccSpec) (i : Nat) : Prop where
  info : OwnerAdmission.Meta t (accPtr p xs i) (row s p xs i)
  signer : t.readU8 (accPtr p xs i+ABI.accIsSignerOffset) ≠ 0 ↔ (row s p xs i).signer
  writable : t.readU8 (accPtr p xs i+ABI.accIsWritableOffset) ≠ 0 ↔ (row s p xs i).account.writable
  executable : t.readU8 (accPtr p xs i+ABI.accIsExecutableOffset) ≠ 0 ↔ (row s p xs i).executable
  funds : t.readU64 (accPtr p xs i+ABI.accLamportsOffset) = (descriptor xs i).lamports

variable (h : BankObserved.Input s p xs len) (f : Frame s t used)
include h f

theorem view (idx : i < xs.length) (first : (descriptor xs i).isDup = false) :
    View s t p xs i := by
  obtain ⟨a,low,_,_,fit⟩ := BankLayout.slot h.wire (BankTable.member idx) first
  have full := BankFrame.header a first
    (fun x lo _ => f.keep x (Nat.le_trans h.low (Nat.le_trans low lo))) (by omega)
  rw [ValidAccSlot,ite_eq_right (by simp [first])] at full
  obtain ⟨_,sign,write,exec,_,_,funds,_⟩ := full
  have original := (BankSlot.setup h.wire h.low (BankTable.member idx) first).1
  refine ⟨OwnerAdmission.metaAfter original.info (below f) (by have := f.level;omega),?_,?_,?_,funds⟩
  · rw [sign];exact bne_iff_ne.symm
  · rw [write];exact bne_iff_ne.symm
  · rw [exec];exact bne_iff_ne.symm

theorem linked (g : 0 < xs.length) (dst : i < xs.length) (sys : j < xs.length)
    (payer : (descriptor xs 0).isDup = false) (target : (descriptor xs i).isDup = false)
    (program : (descriptor xs j).isDup = false) :
    CreateFresh.Linked t (accPtr p xs 0) (accPtr p xs i) (accPtr p xs j)
      (row s p xs 0) (row s p xs i) (row s p xs j) (descriptor xs i).lamports := by
  have a := view h f g payer
  have b := view h f dst target
  have c := view h f sys program
  exact ⟨a.info,b.info,c.info,a.signer,a.writable,b.writable,c.executable,b.executable,
    b.funds,by rw [BankTable.size];exact UInt64.toNat_lt _⟩

theorem required (g : 0 < xs.length) (dst : i < xs.length) (sys : j < xs.length)
    (ok : Create.fresh (accPtr p xs 0) (accPtr p xs i) (accPtr p xs j) t = .ok () u) :
    (descriptor xs 0).isDup = false ∧ (descriptor xs i).isDup = false ∧
    (descriptor xs j).isDup = false ∧ (descriptor xs i).lamports = 0 ∧
    CreateFresh.Ready (row s p xs 0) (row s p xs i) (row s p xs j) 0 ∧ u = t := by
  have marks := ok
  simp only [Create.fresh,bind_ok_iff,OwnerContext.one,requireNonDup_ok_iff,
    requireSigner_ok_iff,requireWritable_ok_iff] at marks
  obtain ⟨_,⟨a,rfl⟩,_,⟨_,rfl⟩,_,⟨_,rfl⟩,_,⟨b,rfl⟩,_,⟨_,rfl⟩,_,⟨c,rfl⟩,_⟩ := marks
  have ga := BankDescriptor.original h g f a
  have db := BankDescriptor.original h dst f b
  have yc := BankDescriptor.original h sys f c
  obtain ⟨ready,eq⟩ := (CreateFresh.fresh (linked h f g dst sys ga db yc)).mp ok
  have zero := ready.2.2.2.1
  exact ⟨ga,db,yc,zero,zero ▸ ready,eq⟩

end Program.BankSetupFresh
