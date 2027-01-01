import OrderRule
import FirmLaneLookup

namespace Program.OrderAddress
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open OwnerScratch GovernCheck
open AccountView (keyPtr dataPtr)
variable {s : SvmState} {b pid : Ptr} {k : Key}

def args (s : SvmState) (b : Ptr) : SvmState :=
  let buf := s.stackSp-128
  let t := {s with stackSp := buf}
  let t := t.writeU64 (buf+80) 0x765f73726564726f
  let t := t.writeU64 (buf+88) 49
  let t := pair t buf 0 (buf+80) 9
  let t := pair t buf 16 (dataPtr b+10) 32
  let t := pair t buf 32 (dataPtr b+42) 32
  let t := pair t buf 48 (dataPtr b+106) 1
  pair t buf 64 (dataPtr b+9) 1

def result (s : SvmState) (b pid : Ptr) :=
  target (args s b) (s.stackSp-128) 5 pid 96

theorem lookup (im : Address.Stored s (keyPtr b) k) (space : 128 ≤ s.stackSp.toNat) :
    Spec s (OrderClose.address b pid s) 128 (result s b pid = some k) := by
  let buf := s.stackSp-128
  have top : buf.toNat + 128 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (128:Ptr).toNat = 128 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have m := writeWord start 80 0x765f73726564726f (by change buf.toNat+80+8 ≤ _;omega)
  have n := writeWord m 88 49 (by change buf.toNat+88+8 ≤ _;omega)
  have f0 := writePair n 0 (buf+80) 9 (by change buf.toNat+0+16 ≤ _;omega)
  have f1 := writePair f0 16 (dataPtr b+10) 32 (by change buf.toNat+16+16 ≤ _;omega)
  have f2 := writePair f1 32 (dataPtr b+42) 32 (by change buf.toNat+32+16 ≤ _;omega)
  have f3 := writePair f2 48 (dataPtr b+106) 1 (by change buf.toNat+48+16 ≤ _;omega)
  have f4 := writePair f3 64 (dataPtr b+9) 1 (by change buf.toNat+64+16 ≤ _;omega)
  have quiet : traceOf (args s b) = traceOf s := by
    simp only [args,pairTrace,wordTrace]
    rfl
  exact MakerAddress.derived (n := 5) (pid := pid) (off := 96) im f4
    (by change buf.toNat+96+32 ≤ _;omega) top quiet

theorem silent (b pid : Ptr) : BankTrace.Silent (OrderClose.address b pid) := by
  intro state
  exact MakerAddress.quiet b pid (state.stackSp-128) 5 96 (args state b)

end Program.OrderAddress
