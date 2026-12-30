import TickLocationImage
import CollectAmounts

namespace Program.TickMemberFunds
open LeanSVM LeanSVM.Verify Venue WideMemory OwnerEvents

/-! Liquid collateral is stored as a whole-atom word plus a separate
fraction. Page contributions include the fraction even when cash changes. -/
def funds (cash fraction : Ptr) := cash.toNat*1000000000000+fraction.toNat

def allowed (cash fraction : Ptr) := fraction.toNat < 10^12 ∧ funds cash fraction ≤ 10^27

def test (cash fraction : Ptr) :=
  fraction < 1000000000000 && (cash < 1000000000000000 ||
    (cash == 1000000000000000 && fraction == 0))

theorem exact (cash fraction : Ptr) : test cash fraction = true ↔ allowed cash fraction := by
  simp only [test,allowed,funds,Bool.and_eq_true,Bool.or_eq_true,decide_eq_true_eq,beq_iff_eq,
    UInt64.lt_iff_toNat_lt,← UInt64.toNat_inj,UInt64.toNat_zero,
    show (1000000000000:Ptr).toNat = 1000000000000 by rfl,
    show (1000000000000000:Ptr).toNat = 1000000000000000 by rfl]
  omega

def calculate (dst cash fraction : Ptr) : SolanaM Unit := do
  let rem ← stackAlloc 16
  Wide.set rem fraction 0
  Wide.product (dst+59) cash 1000000000000
  Wide.add (dst+59) (dst+59) rem

structure Room (s : SvmState) (dst : Ptr) : Prop where
  room : 96 ≤ s.stackSp.toNat
  above : s.stackSp.toNat ≤ dst.toNat
  endPos : dst.toNat+83 ≤ 2^64

structure Result (s t : SvmState) (dst cash fraction : Ptr) : Prop where
  val : value t (dst+59) = funds cash fraction
  level : t.stackSp.toNat+16 = s.stackSp.toNat
  quiet : traceOf t = traceOf s
  keep : ∀ j : Ptr, s.stackSp.toNat ≤ j.toNat → Outside (dst+59) j → t.mem j = s.mem j

variable {s : SvmState} {dst cash fraction : Ptr}

theorem run (space : Room s dst) (ok : allowed cash fraction) :
    ∃ t, calculate dst cash fraction s = .ok () t ∧ Result s t dst cash fraction := by
  obtain ⟨room,above,cap⟩ := space
  let a := s.stackSp-16
  let z := {s with stackSp := a}
  have pos : a.toNat+16 = s.stackSp.toNat := by
    rw [show a = s.stackSp-16 by rfl,UInt64.toNat_sub_of_le _ _
      (show (16:Ptr) ≤ s.stackSp by rw [UInt64.le_iff_toNat_le];change 16 ≤ _;omega)]
    change s.stackSp.toNat-16+16 = _
    omega
  have addr : (dst+59).toNat = dst.toNat+59 := u64_add_ofNat_toNat_noWrap (k := 59) (by omega)
  have fa : Fits a := by unfold Fits;omega
  have fit : Fits (dst+59) := by unfold Fits;omega
  obtain ⟨u,one,rem⟩ := WideOperation.set z fa fraction 0
  obtain ⟨v,two,prod⟩ := WideOperation.product u fit cash 1000000000000
  obtain ⟨t,three,out⟩ := WideOperation.add v fit (dst+59) a
  rw [prod.eq,prod.other fa (Or.inr (by omega)),rem.eq] at out
  have frac : WideValue.join fraction 0 = fraction.toNat := by simp [WideValue.join]
  rw [frac] at out
  change Stored v t (dst+59) (funds cash fraction % 2^128) at out
  rw [Nat.mod_eq_of_lt (show funds cash fraction < 2^128 from Nat.lt_of_le_of_lt ok.2 (by decide))] at out
  have all := prod.append out
  refine ⟨t,?_,out.eq,?_,all.quiet.trans rem.quiet,?_⟩
  · rw [calculate]
    exact (bind_ok_iff ..).mpr ⟨a,z,rfl,(bind_ok_iff ..).mpr ⟨(),_,one,
      (bind_ok_iff ..).mpr ⟨(),_,two,three⟩⟩⟩
  · rw [all.level,rem.level]
    exact pos
  · intro j hi diff
    exact (all.keep j diff).trans (rem.keep j (by unfold Outside inSpanNat;omega))

end Program.TickMemberFunds
