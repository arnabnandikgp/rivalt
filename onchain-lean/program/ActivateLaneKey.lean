import ActivateInsurance

namespace Program.ActivateLaneKey
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts Governance OwnerImage OwnerScratch OwnerEvents GovernInput GovernCheck

abbrev buf (s : SvmState) := s.stackSp-112
def start (s : SvmState) := {s with stackSp := buf s}

def named (s : SvmState) (budget : Bool) : SvmState :=
  let p := buf s
  if budget then ((start s).writeU64 (p+64) 0x657275736f707865).writeU32 (p+72) 0x7061635f
  else (start s).writeU32 (p+64) 0x656566

def args (s : SvmState) (m acc : Ptr) (budget : Bool) :=
  let p := buf s
  let t := (named s budget).writeU16 (p+76) 0
  let t := pair t p 0 (p+64) (if budget then 12 else 3)
  let t := pair t p 16 (AccountView.dataPtr m+42) 4
  let t := pair t p 32 (p+76) 2
  pair t p 48 (AccountView.dataPtr acc+9) 1

def seeds (m : Raw) (budget : Bool) :=
  [Creation.seed (if budget then "exposure_cap" else "fee"),field m 42 4,Creation.zeros 2]

def result (s : SvmState) (m acc pid : Ptr) (budget : Bool) :=
  target (args s m acc budget) (buf s) 4 pid 80

def lookup (m acc pid p : Ptr) (budget : Bool) : SolanaM Unit := do
  storeU16 p 76 0
  Owner.seed p 0 (p+64) (if budget then 12 else 3)
  Owner.seed p 16 (AccountView.dataPtr m+42) 4
  Owner.seed p 32 (p+76) 2
  Owner.seed p 48 (AccountView.dataPtr acc+9) 1
  Govern.checkAddress acc pid p 4 (p+80)

structure View (s : SvmState) (m acc pid : Ptr) (e : Env) (terms a : Raw) (budget : Bool) : Prop where
  image : Image s acc a
  id : Address.Stored s pid e.runtime.clearing
  market : Address.Stored s (AccountView.keyPtr m) terms.account.key
  size : a.data.length = if budget then 76 else 69
  room : 112 ≤ s.stackSp.toNat
  address : Derives e a (seeds terms budget) (result s m acc pid budget)

variable {s : SvmState} {m acc pid : Ptr} {e : Env} {terms a : Raw} {budget : Bool}

theorem level (space : 112 ≤ s.stackSp.toNat) : (buf s).toNat+112 = s.stackSp.toNat := by
  rw [buf,u64_sub_toNat_noWrap (by exact space),show (112:Ptr).toNat = 112 by rfl]
  omega

theorem began (space : 112 ≤ s.stackSp.toNat) : Frame s (start s) 112 :=
  ⟨level space,fun _ _ => rfl,rfl⟩

theorem name (space : 112 ≤ s.stackSp.toNat) (budget : Bool) :
    Below s (named s budget) (buf s) := by
  have pos := level space
  have pre : Below s (start s) (buf s) := ⟨rfl,fun _ _ => rfl⟩
  cases budget
  · exact RegisterLookup.writeFour pre 64 0x656566 (by change (buf s).toNat+64+4 ≤ _;omega)
  · have left := writeWord pre 64 0x657275736f707865 (by change (buf s).toNat+64+8 ≤ _;omega)
    exact RegisterLookup.writeFour left 72 0x7061635f (by change (buf s).toNat+72+4 ≤ _;omega)

theorem written (space : 112 ≤ s.stackSp.toNat) (m acc : Ptr) (budget : Bool) :
    Below s (args s m acc budget) (buf s) := by
  have pos := level space
  have hi := s.stackSp.toNat_lt
  have pre := name space budget
  have zero : Below s ((named s budget).writeU16 (buf s+76) 0) (buf s) := by
    have off : (buf s+76).toNat = (buf s).toNat+76 := u64_add_ofNat_toNat_noWrap (k := 76) (by omega)
    refine ⟨pre.sp,?_⟩
    intro x above
    rw [MemBytes.writeU16_mem_outside _ _ _ _ (by omega) (by omega),pre.keep _ above]
  have p0 := writePair zero 0 (buf s+64) (if budget then 12 else 3)
    (by change (buf s).toNat+0+16 ≤ _;omega)
  have p1 := writePair p0 16 (AccountView.dataPtr m+42) 4 (by change (buf s).toNat+16+16 ≤ _;omega)
  have p2 := writePair p1 32 (buf s+76) 2 (by change (buf s).toNat+32+16 ≤ _;omega)
  exact writePair p2 48 (AccountView.dataPtr acc+9) 1 (by change (buf s).toNat+48+16 ≤ _;omega)

theorem checked (h : View s m acc pid e terms a budget) :
    Spec s (lookup m acc pid (buf s) budget (named s budget)) 112
      (e.derive (seeds terms budget) = some (a.account.key,byte a 9)) := by
  have pos := level h.room
  have step : lookup m acc pid (buf s) budget (named s budget) =
      Govern.checkAddress acc pid (buf s) 4 (buf s+80) (args s m acc budget) := rfl
  rw [step]
  have quiet : traceOf (args s m acc budget) = traceOf s := by cases budget <;> rfl
  exact address (count := 4) (pid := pid) (off := 80) h.image (written h.room m acc budget)
    (by change (buf s).toNat+80+32 ≤ _;omega) pos quiet h.address

end Program.ActivateLaneKey
