import PackedSpace

namespace Program.PackedSuffix
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OrderRule (Row)
open PackedPlan (distinct)
open AccountView (dataPtr)
open BankTable (descriptor)
open BankSlot (Slot)
open StartInput (Input)
open PackedSpace (Suffix)
open PackedInput (many separate)
open BankFundMeta (Fixed info bit)
variable {s t : SvmState} {z p : Ptr} {a b c d sys other : Row} {k : Key} {rt : StartRule.Runtime}
    {xs : List SerializedAccSpec} {len : Ptr} {r : Ptr} {i : Nat} {rest : List Row}

theorem carried (q : Suffix s t z) (later : z.toNat ≤ r.toNat)
    (bound : r.toNat + 88 < 2^64) (im : Slot s r other.raw other.funds) :
    Slot t r other.raw other.funds := by
  have size : (r+ABI.accDataLenOffset).toNat = r.toNat+80 :=
    u64_add_ofNat_toNat_noWrap (k := 80) (by omega)
  have data : (dataPtr r).toNat = r.toNat+88 := u64_add_ofNat_toNat_noWrap (k := 88) (by omega)
  have fix : Fixed s t r :=
    ⟨by omega,q.level,fun _ l _ => q.same _ (by omega),fun _ l _ => q.same _ (by omega)⟩
  have funds := BankFrame.word (s := s) (t := t) (q := r) (i := 88)
    (fun _ l _ => q.same _ (by omega)) (by omega) 72 (by decide)
  exact ⟨info fix im.info,BankFundMeta.keep im.data (fun _ l _ => q.same _ (by omega)),im.high,
    (bit fix 1 (by decide)) ▸ im.signer,(bit fix 2 (by decide)) ▸ im.writable,
    (bit fix 3 (by decide)) ▸ im.executable,funds.trans im.balance,Nat.le_trans q.level im.flag⟩

variable (q : Input s p len xs rt (a::b::c::d::sys::rest)) (diff : distinct a b c d sys)
    (keep : Suffix s t (accPtr p xs 4))
include q diff keep

theorem cursor :
    AccountView.nextCursor (accPtr p xs 4) t = .ok (accPtr p xs 5) t := by
  have sz := many q
  have orig := ((separate q).mpr diff).2
  have eq := ((nextCursor_ok_iff ..).mp (q.bank.wire.nextCursor_at (k := 4) (by omega))).2
  have fit := (BankLayout.slot q.bank.wire (BankTable.member (by omega)) orig).2.2.2.2
  have word := BankFrame.word (s := s) (t := t) (q := accPtr p xs 4) (i := 88)
    (fun _ l _ => keep.same _ l) (by omega) 80 (by decide)
  change t.readU64 (accPtr p xs 4+ABI.accDataLenOffset) = _ at word
  refine (nextCursor_ok_iff ..).mpr ⟨rfl,?_⟩
  rw [word,show t.readU8 (accPtr p xs 4) = s.readU8 (accPtr p xs 4)
    from keep.same _ (Nat.le_refl _)]
  exact eq

omit diff in
theorem marker (idx : 5 < xs.length) :
    t.mem (accPtr p xs 5) = ABI.nonDupMarker ↔ (descriptor xs 5).isDup = false := by
  rw [keep.same _ (BankFundSpace.monotone q.bank (by decide) (Nat.le_of_lt idx))]
  constructor
  · exact BankShape.original (BankDescriptor.valid q.bank idx)
  · intro orig
    have valid := BankDescriptor.valid q.bank idx
    rw [ValidAccSlot,ite_eq_right (by simp [orig])] at valid
    exact valid.1

end Program.PackedSuffix
