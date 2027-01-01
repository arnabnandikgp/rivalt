import PlacementRefusal
import RegisterGuard

namespace Program.PlacementSeed
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open Governance GovernInput GovernCheck OwnerScratch
open AccountView (dataPtr)
variable {s : SvmState} {src p pid : Ptr} {m : Raw} {e : Env}

/-- One key after a four-byte prefix, followed by the stored bump.
The signing domain uses the domain key. The execution record uses
the financial key at offset ten in its own data. -/
def args (s : SvmState) (name : UInt32) (src p : Ptr) :=
  let buf := s.stackSp-88
  let a := {s with stackSp := buf}
  let b := pair (a.writeU32 (buf+48) name) buf 0 (buf+48) 4
  let c := pair b buf 16 src 32
  pair c buf 32 (dataPtr p+9) 1

def check (name : UInt32) (src p pid : Ptr) : SolanaM Unit := do
  let buf ← stackAlloc 88
  storeU32 buf 48 name
  Owner.seed buf 0 (buf+48) 4
  Owner.seed buf 16 src 32
  Owner.seed buf 32 (dataPtr p+9) 1
  Govern.checkAddress p pid buf 3 (buf+56)

def result (s : SvmState) (name : UInt32) (src p pid : Ptr) :=
  target (args s name src p) (s.stackSp-88) 3 pid 56

theorem derive (name : UInt32) (seed : Bytes) (im : Image s p m)
    (space : 88 ≤ s.stackSp.toNat)
    (link : Derives e m [encode 4 name.toNat,seed] (result s name src p pid)) :
    Spec s (check name src p pid s) 88
      (e.derive [encode 4 name.toNat,seed] = some (m.account.key,byte m 9)) := by
  let buf := s.stackSp-88
  have top : buf.toNat + 88 = s.stackSp.toNat := by
    unfold buf
    rw [u64_sub_toNat_noWrap (by exact space),show (88:Ptr).toNat = 88 by rfl];omega
  have start : Below s {s with stackSp := buf} buf := ⟨rfl,fun _ _ => rfl⟩
  have initial := RegisterLookup.writeFour start 48 name (by change buf.toNat+48+4 ≤ _;omega)
  have a := writePair initial 0 (buf+48) 4 (by change buf.toNat+0+16 ≤ _;omega)
  have b := writePair a 16 src 32 (by change buf.toNat+16+16 ≤ _;omega)
  have c := writePair b 32 (dataPtr p+9) 1 (by change buf.toNat+32+16 ≤ _;omega)
  have stable : traceOf (args s name src p) = traceOf s := by
    simp only [args,pairTrace,RegisterLookup.fourTrace];rfl
  exact address (count:=3) (pid:=pid) (off:=56) im c
    (by change buf.toNat+56+32 ≤ _;omega) top stable link

end Program.PlacementSeed
