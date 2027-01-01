import MakerManageCheck
import BankCounterFrame
import BankActiveQuiet
import CashVaultBuffer

namespace Program.MakerManageLookup
open LeanSVM LeanSVM.Verify Venue Wire CashAccounts CashWire OwnerImage OwnerEvents
open MakerDynamic GovernInput GovernCheck
open MakerInitRule (part)
open Governance (asBytes)
variable {s t u post : SvmState} {p o a b pid ix clk len count : Ptr}
    {owner ctrl book out : Raw} {msg event : Bytes}
    {xs : List SerializedAccSpec} {keys : Nat → Key} {e : MakerRule.Env}
open MakerManageRule

open OwnerScratch
abbrev buf (s : SvmState) := s.stackSp-128

def args (s : SvmState) (capital : Ptr) :=
  let p := buf s
  let t := {s with stackSp := p}
  let t := (t.writeU64 (p+32) 0x74635f72656b616d).writeU16 (p+40) 0x6c72
  let t := pair t p 0 (p+32) 10
  let t := pair t p 16 capital 32
  let t := t.writeU64 (p+48) 0xa7cd9a7cc83284ad
  let t := t.writeU64 (p+56) 0x7171a91ef9fe2db5
  let t := t.writeU64 (p+64) 0x9d96e8aa0e4e30bf
  t.writeU64 (p+72) 0xcdc01fd5d76d1a56

def search (s : SvmState) (b : Ptr) :=
  let p := buf s
  tryFindProgramAddress p 2 (p+48) (p+80) (p+112) (args s b)

def result (s : SvmState) (b : Ptr) : Option Key :=
  match search s b with
  | .err _ _ => none
  | .ok rc t => if rc = 0 then
      some (BitVec.ofNat 256 (decode (AccountImage.pub (readPubkey t (buf s+80)))))
    else none

theorem setup (room : 128 ≤ s.stackSp.toNat) (b : Ptr) : Frame s (args s b) 128 := by
  let p := buf s
  have top : p.toNat+128 = s.stackSp.toNat := by
    rw [show p = s.stackSp-128 from rfl,u64_sub_toNat_noWrap (by exact room),
      show (128:Ptr).toNat = 128 by rfl]
    omega
  have start : Below s {s with stackSp := p} p := ⟨rfl,fun _ _ => rfl⟩
  have tag := writeWord start 32 0x74635f72656b616d (by change p.toNat+32+8 ≤ _;omega)
  have endTag := CashVaultBuffer.writeHalf tag 40 0x6c72 (by change p.toNat+40+2 ≤ _;omega)
  have one := writePair endTag 0 (p+32) 10 (by change p.toNat+0+16 ≤ _;omega)
  have two := writePair one 16 b 32 (by change p.toNat+16+16 ≤ _;omega)
  have u := writeWord two 48 0xa7cd9a7cc83284ad (by change p.toNat+48+8 ≤ _;omega)
  have v := writeWord u 56 0x7171a91ef9fe2db5 (by change p.toNat+56+8 ≤ _;omega)
  have w := writeWord v 64 0x9d96e8aa0e4e30bf (by change p.toNat+64+8 ≤ _;omega)
  have z := writeWord w 72 0xcdc01fd5d76d1a56 (by change p.toNat+72+8 ≤ _;omega)
  exact ⟨top,z.keep,rfl⟩

theorem returned (room : 128 ≤ s.stackSp.toNat)
    (ok : search s b = .ok 0 t) : Frame s t 128 := by
  have fr := setup room b
  have level : (buf s).toNat+128 = s.stackSp.toNat := fr.level
  have hi := s.stackSp.toNat_lt
  have addr : (buf s+80).toNat = (buf s).toNat+80 := u64_add_ofNat_toNat_noWrap (k := 80) (by omega)
  have bump : (buf s+112).toNat = (buf s).toNat+112 := u64_add_ofNat_toNat_noWrap (k := 112) (by omega)
  unfold search at ok
  refine ⟨?_,?_,(CollectCall.quiet ok).trans fr.trace⟩
  · rw [tryFindProgramAddress_preservesStackSp _ _ _ _ _ _ _ _ ok]
    exact fr.level
  · intro j high
    exact (CollectCall.preserved ok (by omega) j (by omega) (by omega)).trans (fr.keep j high)

end Program.MakerManageLookup
