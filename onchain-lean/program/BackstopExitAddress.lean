import BackstopExitHeader

namespace Program.BackstopExitAddress
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open AccountView (keyPtr dataPtr)
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row}
open BackstopExitRule
variable {f : Fixed}
open BackstopExitHeader (Slots slots Images)
open StartInput (Input)
variable {q : Slots}
open OwnerScratch
open GovernCheck (Spec)
variable {a b : Raw} {parent lo hi : Ptr} {k : Key}

def args (s : SvmState) (p parent lo hi len : Ptr) :=
  let buf := s.stackSp-112
  let t := {s with stackSp := buf}
  let u := (t.writeU64 (buf+64) lo).writeU64 (buf+72) hi
  let a := pair u buf 0 (buf+64) len
  let b := pair a buf 16 (keyPtr parent) 32
  let c := pair b buf 32 (dataPtr p+74) 4
  pair c buf 48 (dataPtr p+9) 1

def lookup (s : SvmState) (p parent pid lo hi len : Ptr) :=
  GovernCheck.target (args s p parent lo hi len) (s.stackSp-112) 4 pid 80

theorem derived (im : Address.Stored s (keyPtr p) k) (space : 112 ≤ s.stackSp.toNat) :
    Spec s (BackstopExit.address p parent pid lo hi len s) 112
      (lookup s p parent pid lo hi len = some k) := by
  let buf := s.stackSp-112
  have top : buf.toNat + 112 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (112:Ptr).toNat = 112 by rfl]
    omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have name := writeWord start 64 lo (by change buf.toNat+64+8 ≤ _;omega)
  have tag := writeWord name 72 hi (by change buf.toNat+72+8 ≤ _;omega)
  have f0 := writePair tag 0 (buf+64) len (by change buf.toNat+0+16 ≤ _;omega)
  have f1 := writePair f0 16 (keyPtr parent) 32 (by change buf.toNat+16+16 ≤ _;omega)
  have f2 := writePair f1 32 (dataPtr p+74) 4 (by change buf.toNat+32+16 ≤ _;omega)
  have f3 := writePair f2 48 (dataPtr p+9) 1 (by change buf.toNat+48+16 ≤ _;omega)
  exact MakerAddress.derived (n:=4) (pid:=pid) (off:=80) im f3
    (by change buf.toNat+80+32 ≤ _;omega) top rfl

theorem marginFields (who : Address.Stored s (keyPtr parent) b.account.key)
    (im : MakerHeader.Image s p a) (wide : 162 ≤ a.data.length) (t : SvmState) :
    BackstopExit.margin parent p s = .ok () t ↔ margin b a ∧ t = s := by
  have stored : AccountImage.KeyAt s (dataPtr p+42) (key a 42) :=
    AccountImage.asKey im.bytes 42 (by omega)
  have ver : s.mem (dataPtr p+8) = byte a 8 := AccountImage.asByte im.bytes 8 (by omega)
  have kind : s.mem (dataPtr p+79) = byte a 79 := AccountImage.asByte im.bytes 79 (by omega)
  have mode : s.mem (dataPtr p+78) = byte a 78 := AccountImage.asByte im.bytes 78 (by omega)
  have closed : s.mem (dataPtr p+82) = byte a 82 := AccountImage.asByte im.bytes 82 (by omega)
  simp [BackstopExit.margin,margin,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,
    require_ok_iff,AccountImage.keyEq stored who.bytes.data,and_assoc]
  grind

theorem activeFields (who : Address.Stored s (keyPtr parent) b.account.key)
    (im : MakerHeader.Image s p a) (wide : 127 ≤ a.data.length) (t : SvmState) :
    BackstopExit.active parent p s = .ok () t ↔ active b a ∧ t = s := by
  have stored : AccountImage.KeyAt s (dataPtr p+10) (key a 10) :=
    AccountImage.asKey im.bytes 10 (by omega)
  have ver : s.mem (dataPtr p+8) = byte a 8 := AccountImage.asByte im.bytes 8 (by omega)
  have on : s.mem (dataPtr p+118) = byte a 118 := AccountImage.asByte im.bytes 118 (by omega)
  simp [BackstopExit.active,active,bind_ok_iff,OwnerContext.one,requireKeyEq_ok_iff,
    require_ok_iff,AccountImage.keyEq stored who.bytes.data,and_assoc]
  grind

end Program.BackstopExitAddress
