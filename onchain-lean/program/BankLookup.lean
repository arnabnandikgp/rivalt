import BankScratch

namespace Program.BankLookup
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage
open BankWire GovernRoute
variable {s t : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {i j n : Nat}

open GovernInput BankTable
variable {u v : SvmState} {q pid width tag code : Ptr} {used : Nat} {e : Governance.Env}
open BankObserved
open OwnerScratch OwnerEvents GovernLookup

open BankScratch

theorem domain (space : 88 ≤ s.stackSp.toNat) (ok : domainKey q pid s = .ok () t) :
    Frame s t 88 := by
  obtain ⟨top,args,quiet⟩ := three (q := q) space 0x6e69616d6f64 (AccountView.dataPtr q+10) 2
  exact finish (q := q) (pid := pid) (count := 3) (off := 56) args top (by decide) quiet ok

theorem market (space : 88 ≤ s.stackSp.toNat) (ok : marketKey q pid s = .ok () t) :
    Frame s t 88 := by
  obtain ⟨top,args,quiet⟩ := three (q := q) space 0x74656b72616d (AccountView.dataPtr q+42) 4
  exact finish (q := q) (pid := pid) (count := 3) (off := 56) args top (by decide) quiet ok

theorem state (f : Frame s t 88)
    (ok : GovernMarket.stateKey (s.stackSp-88) q pid t = .ok () u) :
    Frame s u 88 := by
  let buf := s.stackSp-88
  have level := f.level
  have top : buf.toNat+88 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by change 88 ≤ _;omega),show (88:Ptr).toNat = 88 by rfl]
    omega
  have start : Below s t buf := ⟨UInt64.toNat_inj.mp (by omega),f.keep⟩
  have name := writeWord start 48 0x65746174736d (by change buf.toNat+48+8 ≤ _;omega)
  have args : Below s (GovernMarket.stateArgs t buf q) buf :=
    writePair name 32 (AccountView.dataPtr q+9) 1 (by change buf.toNat+32+16 ≤ _;omega)
  exact finish (q := q) (pid := pid) (count := 3) (off := 56) args top (by decide) f.trace ok

end Program.BankLookup
