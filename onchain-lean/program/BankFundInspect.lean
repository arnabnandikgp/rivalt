import BankFundPlace

namespace Program.BankFundInspect
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}
open BankWire BankSetupWire BankSetupTable BankSetupMap ObserveFundBank
variable {v w z : SvmState} {acc : Bool} {b : UInt8} {k q d m g pid : Ptr} {keys : Nat → Key}
open BankFundSpace BankFundScope
variable (h : BankObserved.Input s p xs len) (count : xs.length = 9)
    (pre : Prefix xs (receiver s p xs len))
open BankFundPlace
variable (f : Frame s t 336) (dst : (descriptor xs 6).isDup = false)
    (one : Invoked t u p xs false)

include h count pre f dst one

theorem accumulator (ok : create p xs len true u = .ok () v) :
    (descriptor xs 7).isDup = false ∧ (descriptor xs 7).lamports = 0 := by
  obtain ⟨w,start,_⟩ := parts ok
  obtain ⟨mark,zero,_⟩ := fresh start
  have level : t.stackSp.toNat ≤ ACC_MEM_LO.toNat := by have := f.level;have := h.low;omega
  have keep {k : Ptr} (hi : (accPtr p xs 7).toNat ≤ k.toNat) :=
    BankFundPlace.kept (acc := false) h count pre dst level one (i := 7) (by decide) (by omega) hi
  change u.mem (accPtr p xs 7) = ABI.nonDupMarker at mark
  rw [keep (Nat.le_refl _)] at mark
  have orig := BankDescriptor.original h (i := 7) (by omega) f mark
  have info := BankFundSpace.slot h (by omega) orig
  have view := BankSetupFresh.view h f (by omega) orig
  have high := (accPtr p xs 8).toNat_lt
  have top : (accPtr p xs 7).toNat+88+10240 ≤ (accPtr p xs 8).toNat := info.pad
  have word := BankFrame.word (s := t) (t := u) (q := accPtr p xs 7) (i := 88)
    (fun _ low _ => keep low) (by omega) 72 (by decide)
  exact ⟨orig,view.funds.symm.trans (word.symm.trans zero)⟩

variable (accum : (descriptor xs 7).isDup = false) (two : Invoked u v p xs true)
include accum two

theorem between (low : (accPtr p xs 1).toNat ≤ k.toNat) (high : k.toNat < (accPtr p xs 6).toNat) :
    v.mem k = s.mem k := by
  have a := (BankFundSpace.slot h (by omega) pre.1.config.original).low
  have level := f.level
  have floor := h.low
  have down := one.frame.stack
  have endAt : k.toNat < (accPtr p xs 7).toNat :=
    Nat.lt_of_lt_of_le high (monotone h (by decide) (by omega))
  exact (two.frame.keep k (by omega) (earlier h count pre accum low endAt)).trans
    ((one.frame.keep k (by omega) (earlier h count pre dst low high)).trans (f.keep k (by omega)))

theorem tail (low : (accPtr p xs 8).toNat ≤ k.toNat) : v.mem k = s.mem k := by
  have start := h.wire.accPtr_toNat (k := 8) (by omega)
  have a := h.wire.aboveAccLo
  have level := f.level
  have floor := h.low
  have down := one.frame.stack
  exact (BankFundPlace.kept (acc := true) h count pre accum (by omega) two (i := 8) (by decide) (by omega) low).trans
    ((BankFundPlace.kept (acc := false) h count pre dst (by omega) one (i := 8) (by decide) (by omega) low).trans (f.keep k (by omega)))

theorem snapshot (ok : ObserveFundRoute.risk (ObserveFundRoute.slots p xs len) v = .ok () w) :
    Field xs 5 243 (receiver s p xs len) := by
  have check : Checked v (accPtr p xs 5) (OwnerPair.program p xs len) 243 := BankAdminBody.risk ok
  have lo := monotone h (i := 1) (j := 5) (by decide) (by omega)
  have lt := monotone h (i := 5) (j := 6) (by decide) (by omega)
  have first : (descriptor xs 5).isDup = false := by
    have valid := BankDescriptor.valid h (i := 5) (by omega)
    have idx : 5 < xs.length := by omega
    have step := accOffsetNat_succ (accs := xs) (k := 5) (by omega)
    have above := h.wire.accPtr_toNat (k := 5) (by omega)
    have next := h.wire.accPtr_toNat (k := 6) (by omega)
    have flag := check.marker
    by_cases dup : xs[5].isDup = true
    · have stride : xs[5].stride.toNat = 8 := by rw [SerializedAccSpec.stride,ite_eq_left dup];rfl
      change accOffsetNat xs 6 = accOffsetNat xs 5 + xs[5].stride.toNat at step
      rw [between h count pre f dst one accum two lo (by omega)] at flag
      exact BankShape.original valid flag
    · have eq := (List.getElem?_eq_some_iff.mp (BankTable.member (xs := xs) (i := 5) (by omega))).choose_spec
      rw [← eq]
      exact Bool.eq_false_iff.mpr dup
  have bound := BankLayout.slot h.wire (BankTable.member (by omega)) first
  have upper : (accPtr p xs 5).toNat+88+(descriptor xs 5).dataLen.toNat ≤ (accPtr p xs 6).toNat :=
    bound.2.2.1
  have size := (accPtr p xs 6).toNat_lt
  have same : BankFrame.same s v (accPtr p xs 5) 88 := by
    intro a left right
    exact between h count pre f dst one accum two (by omega) (by omega)
  have full := BankFrame.header bound.1 first same (by omega)
  rw [ValidAccSlot,ite_eq_right (by simp [first])] at full
  have stored := (BankLayout.instruction h.wire h.low).2.2
  have fit := stored.bytes.fits
  rw [Wire.width] at fit
  have endAt : (accPtr p xs 8).toNat ≤ (OwnerPair.message p xs).toNat :=
    BankFundSpace.after h (i := 7) (by omega)
  have limit := h.wire.noWrap
  have msg := h.wire.accPtr_toNat (k := xs.length) (Nat.le_refl _)
  change (afterAccsPtr p xs).toNat = p.toNat+8+totalAccsBytes xs at msg
  have start : (OwnerPair.message p xs).toNat = (afterAccsPtr p xs).toNat+8 :=
    u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  have prog : (OwnerPair.program p xs len).toNat = (OwnerPair.message p xs).toNat+len.toNat :=
    u64_add_toNat_noWrap (by omega)
  have pid : BankFrame.same s v (OwnerPair.program p xs len) 32 :=
    fun _ ge _ => tail h count pre f dst one accum two (by omega)
  have eq := BankFrame.pubkey pid fit 0 (by decide)
  rw [show UInt64.ofNat 0 = 0 by rfl,UInt64.add_zero] at eq
  exact ⟨first,congrArg UInt64.toNat (full.2.2.2.2.2.2.2.1.symm.trans check.size),
    full.2.2.2.2.2.1.symm.trans (check.owner.trans eq)⟩

end Program.BankFundInspect
