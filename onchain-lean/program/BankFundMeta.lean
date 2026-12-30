import BankFundRequired

namespace Program.BankFundMeta
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
variable {s t u : SvmState} {p len : Ptr}

open BankTable BankAuthority BankObserved Governance GovernInput GovernCheck
variable {xs : List SerializedAccSpec} {e : Env} {i j n used : Nat} {code : Ptr}
open BankWire BankSetupWire BankSetupTable BankSetupMap ObserveFundBank
variable {v w z : SvmState} {acc : Bool} {b : UInt8} {k q d m g pid : Ptr} {keys : Nat → Key}
open BankFundScope BankFundRequired
variable {num : Ptr} {bs : Bytes} {a : Raw}

theorem keep (im : BytesAt s q bs) (eq : BankFrame.same s t q bs.length) :
    BytesAt t q bs := by
  refine ⟨im.fits,?_⟩
  intro i idx
  have := im.fits
  have off : (q + UInt64.ofNat i).toNat = q.toNat + i := u64_add_ofNat_toNat_noWrap (by omega)
  rw [eq _ (by omega) (by omega),im.data]

structure Fixed (s t : SvmState) (q : Ptr) : Prop where
  fit : q.toNat+88 ≤ 2^64
  level : t.stackSp.toNat ≤ s.stackSp.toNat
  left : BankFrame.same s t q 72
  right : BankFrame.same s t (q+ABI.accDataLenOffset) 8

theorem info (fix : Fixed s t q) (old : OwnerAdmission.Meta s q a) : OwnerAdmission.Meta t q a := by
  have fit := fix.fit
  have key : (AccountView.keyPtr q).toNat = q.toNat + 8 := u64_add_ofNat_toNat_noWrap (k := 8) (by omega)
  have owner : (AccountView.ownerPtr q).toNat = q.toNat + 40 := u64_add_ofNat_toNat_noWrap (k := 40) (by omega)
  refine ⟨Nat.le_trans fix.level old.above,(fix.left _ (Nat.le_refl _) (by omega)).trans old.marker,
    ⟨Nat.le_trans fix.level old.address.above,keep old.address.bytes ?_⟩,
    ⟨Nat.le_trans fix.level old.program.above,keep old.program.bytes ?_⟩,
    keep old.length ?_,Nat.le_trans fix.level old.room⟩
  · rw [Wire.width]
    intro k l r
    exact fix.left _ (by omega) (by omega)
  · rw [Wire.width]
    intro k l r
    exact fix.left _ (by omega) (by omega)
  · rw [Wire.width];exact fix.right

theorem bit (fix : Fixed s t q) (off : Nat) (small : off < 72) :
    t.readU8 (q+UInt64.ofNat off) = s.readU8 (q+UInt64.ofNat off) := by
  have fit := fix.fit
  have eq : (q+UInt64.ofNat off).toNat = q.toNat+off := u64_add_ofNat_toNat_noWrap (by omega)
  exact fix.left _ (by omega) (by omega)

variable (h : BankObserved.Input s p xs len) (body : Body xs (receiver s p xs len))
    (f : Frame s t 336) (one : Invoked t u p xs false)
include h body f one

theorem payer : Fixed t u (accPtr p xs 0) := by
  have count := body.count
  have place := BankFundSpace.slot h (by omega) body.parents.1.first
  have first := BankFundSpace.slot h (by omega) body.fund
  have sep := BankFundSpace.prior h (j := 6) (by decide) (by omega) body.parents.1.first
  have top := (accPtr p xs 6).toNat_lt
  have low := place.low
  have lev := f.level
  have floor := h.low
  have coin := place.funds
  have endAt := first.owner
  have lenOff : (accPtr p xs 0+ABI.accDataLenOffset).toNat = (accPtr p xs 0).toNat+80 :=
    u64_add_ofNat_toNat_noWrap (k := 80) (by omega)
  have unchanged (k : Ptr) (above : (accPtr p xs 0).toNat ≤ k.toNat)
      (hi : k.toNat < (accPtr p xs 0).toNat+72 ∨
        (accPtr p xs 0).toNat+80 ≤ k.toNat ∧ k.toNat < (accPtr p xs 0).toNat+88) :
      u.mem k = t.mem k := by
    apply one.frame.keep k (by omega)
    change Outside (accPtr p xs 0) (accPtr p xs 6) _ k
    unfold Outside inSpanNat
    constructor <;> omega
  exact ⟨by omega,one.frame.stack,fun k l r => unchanged k l (.inl r),
    fun k l r => unchanged k (by omega) (by omega)⟩

theorem tail (lo : 7 ≤ i) (idx : i < xs.length) :
    Fixed t u (accPtr p xs i) ∧
    u.readU64 (accPtr p xs i+ABI.accLamportsOffset) =
      t.readU64 (accPtr p xs i+ABI.accLamportsOffset) := by
  have full := (BankLayout.slot h.wire (BankTable.member idx) (original body i idx)).2.2.2.2
  have level : t.stackSp.toNat ≤ ACC_MEM_LO.toNat := by have := f.level;have := h.low;omega
  have same {k : Ptr} (above : (accPtr p xs i).toNat ≤ k.toNat) :=
    BankFundPlace.kept (acc := false) h body.count body.parents body.fund level one (i := i) lo idx above
  have pos : (accPtr p xs i+ABI.accDataLenOffset).toNat = (accPtr p xs i).toNat+80 :=
    u64_add_ofNat_toNat_noWrap (k := 80) (by omega)
  exact ⟨⟨by omega,one.frame.stack,fun _ low _ => same low,fun _ low _ => same (by omega)⟩,
    BankFrame.word (q := accPtr p xs i) (i := 88) (fun _ low _ => same low)
      (by omega) 72 (by decide)⟩

theorem linked :
    CreateFresh.Linked u (accPtr p xs 0) (accPtr p xs 7) (accPtr p xs 8)
      (row s p xs 0) (row s p xs 7) (row s p xs 8) 0 := by
  have cnt := body.count
  have view := BankSetupFresh.linked h f (i := 7) (j := 8) (by omega) (by omega) (by omega)
    body.parents.1.first body.acc body.system
  have g := payer h body f one
  obtain ⟨dst,coin⟩ := tail h body f one (i := 7) (by decide) (by omega)
  have sys := (tail h body f one (i := 8) (by decide) (by omega)).1
  refine ⟨info g view.payer,info dst view.dest,info sys view.program,?_,?_,?_,?_,?_,
    coin.trans (view.funds.trans body.second),view.size⟩
  · exact (bit g 1 (by decide)) ▸ view.signed
  · exact (bit g 2 (by decide)) ▸ view.debit
  · exact (bit dst 2 (by decide)) ▸ view.credit
  · exact (bit sys 3 (by decide)) ▸ view.executable
  · exact (bit dst 3 (by decide)) ▸ view.target

end Program.BankFundMeta
