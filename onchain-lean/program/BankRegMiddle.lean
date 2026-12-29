import BankRegWindow

namespace Program.BankRegMiddle
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open Governance BankRegWire BankRegExtra BankRegTerms BankRegRule BankTable BankAuthority
open BankRegRoute BankWire BankObserved GovernInput
open BankSetupSpace BankSetupRegion CreateBank BankSetupMap
variable {xs : List SerializedAccSpec} {e : Env} {hash : Registry.Digest}
    {keys : Nat → Key} {i j k used : Nat} {q n : Ptr} {w post : SvmState} {b : UInt8}
open BankRegWindow
variable (h : BankObserved.Input s p xs len)
    (idx : j < xs.length) (inside : 0 < i) (lt : i < j)
    (win : Window s w p xs len j)

include h idx win

theorem next (f : Frame w t used) : Window s t p xs len j := by
  have low := h.low
  have top := h.wire.aboveAccLo
  have start := h.wire.accPtr_toNat (k := 1) (by omega)
  have level := f.level
  have sp := win.stack
  exact ⟨by omega,fun k l r => (f.keep k (by omega)).trans (win.keep k l r),keyAfter win.id f⟩

omit h idx in
theorem copy {bs : Bytes} (data : BytesAt s q bs) (start : (accPtr p xs 1).toNat ≤ q.toNat)
    (stop : q.toNat+bs.length ≤ (accPtr p xs j).toNat) : BytesAt w q bs := by
  refine ⟨data.fits,?_⟩
  intro k hk
  have fit := data.fits
  have offset : (q+UInt64.ofNat k).toNat = q.toNat+k := u64_add_ofNat_toNat_noWrap (by omega)
  rw [win.keep _ (by omega) (by omega),data.data]

include inside lt

theorem marker (check : w.mem (accPtr p xs i) = ABI.nonDupMarker) :
    (descriptor xs i).isDup = false := by
  have hi := Nat.lt_trans lt idx
  have first := order h (i := 1) inside (Nat.le_of_lt hi)
  have last := order h (i := i+1) lt (Nat.le_of_lt idx)
  by_cases dupe : (descriptor xs i).isDup = true
  · have step := accOffsetNat_succ hi
    rw [(List.getElem?_eq_some_iff.mp (BankTable.member hi)).choose_spec,
      SerializedAccSpec.stride,ite_eq_left dupe] at step
    have a := h.wire.accPtr_toNat (Nat.le_of_lt hi)
    have b := h.wire.accPtr_toNat (k := i+1) hi
    rw [win.keep _ first (by simp only [show (8:Ptr).toNat = 8 by rfl] at step;omega)] at check
    exact BankShape.original (BankDescriptor.valid h hi) check
  · exact Bool.eq_false_iff.mpr dupe

theorem full (orig : (descriptor xs i).isDup = false) :
    ValidAccSlot w (accPtr p xs i) (descriptor xs i) := by
  have hi := Nat.lt_trans lt idx
  have first := order h (i := 1) inside (Nat.le_of_lt hi)
  have last := order h (i := i+1) lt (Nat.le_of_lt idx)
  have endAt := (BankLayout.slot h.wire (BankTable.member hi) orig).2.2.1
  have limit := (BankLayout.slot h.wire (BankTable.member hi) orig).2.2.2.2
  exact BankFrame.header (BankDescriptor.valid h hi) orig
    (fun k a b => win.keep k (by omega) (by omega)) (by omega)

theorem fieldAt (check : Checked w (accPtr p xs i) (OwnerPair.program p xs len) n) :
    Field xs i n.toNat (receiver s p xs len) := by
  have orig := marker h idx inside lt win check.marker
  have valid := full h idx inside lt win orig
  rw [ValidAccSlot,ite_eq_right (by simp [orig])] at valid
  have addr := (BankLayout.instruction h.wire h.low).2.2
  have id := (AccountImage.keyEq win.id.bytes.data addr.bytes.data).mpr rfl
  exact ⟨orig,congrArg UInt64.toNat (valid.2.2.2.2.2.2.2.1.symm.trans check.size),
    valid.2.2.2.2.2.1.symm.trans (check.owner.trans id)⟩

theorem view (orig : (descriptor xs i).isDup = false) (passive : (descriptor xs i).isExecutable = 0) :
    GovernInput.Image w (accPtr p xs i) (row s p xs i) := by
  have hi := Nat.lt_trans lt idx
  have a := (BankSlot.setup h.wire h.low (BankTable.member hi) orig).1
  have first := order h (i := 1) inside (Nat.le_of_lt hi)
  have last := order h (i := i+1) lt (Nat.le_of_lt idx)
  have f := (BankLayout.slot h.wire (BankTable.member hi) orig).2.2
  have endAt := f.1
  have limit := f.2.2
  have data := (BankSpan.bounds h.wire (BankTable.member hi) orig).data
  have key := (BankSpan.bounds h.wire (BankTable.member hi) orig).key
  have owner : (AccountView.ownerPtr (accPtr p xs i)).toNat = (accPtr p xs i).toNat+40 :=
    u64_add_ofNat_toNat_noWrap (k := 40) (by omega)
  have size : (accPtr p xs i+ABI.accDataLenOffset).toNat = (accPtr p xs i).toNat+80 :=
    u64_add_ofNat_toNat_noWrap (k := 80) (by omega)
  have flag : (accPtr p xs i+ABI.accIsWritableOffset).toNat = (accPtr p xs i).toNat+2 :=
    u64_add_ofNat_toNat_noWrap (k := 2) (by omega)
  have sp := win.stack
  have low := a.info.above
  exact ⟨⟨by omega,(win.keep _ first (by omega)).trans a.info.marker,
    ⟨by omega,copy win a.info.address.bytes (by omega) (by rw [Wire.width];omega)⟩,
    ⟨by omega,copy win a.info.program.bytes (by omega) (by rw [Wire.width];omega)⟩,
    copy win a.info.length (by omega) (by rw [Wire.width];omega),by omega⟩,
    by omega,copy win a.data (by omega) (by rw [BankTable.size];omega),
    by rw [SvmState.readU8,win.keep _ (by omega) (by omega)];exact a.writable,by omega,
    by change ((descriptor xs i).isExecutable != 0) = false;rw [passive];rfl⟩

end Program.BankRegMiddle
