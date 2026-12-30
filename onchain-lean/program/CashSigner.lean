import CashSPL
import LeanSVM.Verify.FourSeedTable

namespace Program.CashSigner
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck CashAccountsRead CashEntry CashDecoded CashPlan CashReload CashRoute CashReturn CashEffects CashPacket CpiInvokeAuto CashStage EventBuffer

/-! Stage the four vault-authority slices in the 96 bytes above the
transfer buffer. Derivation itself belongs to the external runtime. -/
abbrev base (s : SvmState) := s.stackSp-96

def initial (s : SvmState) :=
  let b := base s
  let t := {s with stackSp := b}
  ((t.writeU64 (b+0) 0x75615f746c756176).writeU16 (b+8) 0x6874).writeU16 (b+10) 0

def stage (s : SvmState) (d : Ptr) :=
  let b := base s
  FourSeedTable.staged (initial s) (b+16) b 10 (d+10) 2 (b+10) 2 (d+77) 1

def signed (p : Slots) : Views := ⟨p.tok,p.v,p.mint,p.w,p.auth⟩

abbrev group (s : SvmState) := base s+16+64

theorem pay (s : SvmState) (p : Slots) (n : Ptr) :
    transfer p n true s = Cash.issue p.tok p.v p.mint p.w p.auth n (group s) 1
      (stage s (AccountView.dataPtr p.d)) := by
  have alloc : stackAlloc 96 s = .ok (base s) {s with stackSp := base s} := rfl
  simp only [transfer,ite_true,Cash.pay,Bind.bind,SolanaM.bind,alloc,storeU64,rawStoreU64,
    storeU16,rawStoreU16,FourSeedTable.run]
  rfl

def literal : Bytes := [118,97,117,108,116,95,97,117,116,104]

theorem built {s : SvmState} (room : 96 < s.stackSp.toNat) :
    (base s).toNat + 96 = s.stackSp.toNat := by
  unfold base
  rw [u64_sub_toNat_noWrap (by change 96 ≤ _;omega),show (96:Ptr).toNat = 96 by rfl]
  omega

theorem header {s : SvmState} (room : 96 < s.stackSp.toNat) :
    Sized 96 s (initial s) (base s) (literal ++ [0,0]) := by
  have a := startAt 96 s (base s) (Nat.le_of_eq (built room))
  have b := wide a (base s+0) 0x75615f746c756176 rfl (by decide)
  have c := half b (base s+8) 0x6874 rfl (by decide)
  exact half c (base s+10) 0 rfl (by decide)

theorem frame {s : SvmState} (room : 96 < s.stackSp.toNat) (d : Ptr) :
    Frame s (stage s d) 96 := by
  have size := built room
  have lim := s.stackSp.toNat_lt
  have pos : (base s+16).toNat = (base s).toNat+16 :=
    u64_add_ofNat_toNat_noWrap (k := 16) (by omega)
  refine ⟨size,?_,rfl⟩
  intro j hi
  unfold stage
  dsimp only
  rw [FourSeedTable.outside _ _ _ _ _ _ _ _ _ _ _ (by omega) (by omega)]
  exact (header room).keeps j hi

end Program.CashSigner
