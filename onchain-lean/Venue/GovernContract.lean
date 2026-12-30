import Venue.Engine

/-! The four mutations after record creation. Specify the authority chain,
expected revision, exact changed fields and event independently of dispatch. -/
namespace Venue.GovernContract
open Governance CashAccounts CashWire Wire RiskWire

abbrev Result := List Raw × List Bytes

def Record (e : Env) (a : Raw) (seeds : List Bytes) (n : Nat) (tag : Bytes) : Prop :=
  a.account.program = e.runtime.clearing ∧ a.executable = false ∧ a.data.length = n ∧
  a.data.take 8 = tag ∧ byte a 8 = 7 ∧ e.derive seeds = some (a.account.key,byte a 9)

theorem record_iff (e : Env) (a : Raw) (seeds : List Bytes) (n : Nat) (tag : Bytes) :
    record e a seeds n tag = true ↔ Record e a seeds n tag := by
  simp [record,schema,Record,and_assoc]

def Root (e : Env) (g p d : Raw) : Prop :=
  g.signer ∧ Record e p [[99,102,103]] 42 [45,39,101,43,115,72,131,40] ∧
  key p 10 = g.account.key ∧
  Record e d [[100,111,109,97,105,110],field d 10 2] 82 [167,191,231,63,146,41,115,27]

def Pair (e : Env) (d m st : Raw) : Prop :=
  m.account.writable ∧ st.account.writable ∧ key m 10 = d.account.key ∧
  key st 10 = m.account.key ∧
  Record e m [[109,97,114,107,101,116],field m 42 4] 83 [219,190,213,55,0,227,198,154] ∧
  Record e st [[109,115,116,97,116,101],field m 42 4] 51 [0,125,123,215,95,96,164,194]

theorem root_iff (e : Env) (g p d : Raw) :
    (authority e g p && domain e d) = true ↔ Root e g p d := by
  simp [Root,authority,domain,record_iff,and_assoc]

theorem pair_iff (e : Env) (d m st : Raw) :
    (market e d m && state e m st && m.account.writable && st.account.writable) = true ↔
    Pair e d m st := by
  simp [Pair,market,state,record_iff]
  grind

def RoleChange (e : Env) (ix : Bytes) (g p d r : Raw) (z : Result) : Prop :=
  let t := signed ix 8 8
  ix.take 8 = [36,223,162,98,168,209,75,151] ∧ ix.length = 16 ∧
  Record e r [[114,111,108,101],field d 10 2,field r 74 4,[byte r 78],field r 42 32]
    88 [46,219,197,24,233,249,253,154] ∧
  key r 10 = d.account.key ∧ r.account.writable ∧ (t = 0 ∨ e.clock.time < t) ∧
  z = ([g,p,d,{r with data := (put r.data 79
    (encode 8 (t % (2^64)).toNat ++ [if t == 0 then 0 else 1]))}],[])

def StatusChange (ix : Bytes) (g p d m st : Raw) (z : Result) : Prop :=
  let rev := UInt64.ofNat (read ix 8 8)
  let s := UInt8.ofNat (read ix 16 1)
  ix.take 8 = [101,175,83,107,200,141,155,182] ∧ ix.length = 17 ∧
  word st 42 = rev ∧
    ((byte st 50 = 0 ∧ s = 1) ∨ (byte st 50 = 1 ∧ s = 0) ∨ (byte st 50 = 2 ∧ s = 3)) ∧
    ∃ x : UInt64, x.toNat = rev.toNat + 1 ∧
      z = ([g,p,d,m,{st with data := put st.data 42 (encode 8 x.toNat ++ [s])}],[])

def Configure (ix : Bytes) (g p d m st : Raw) (z : Result) : Prop :=
  let rev := UInt64.ofNat (read ix 8 8)
  let feed := BitVec.ofNat 256 (read ix 16 32)
  let im := read ix 48 2
  let mm := read ix 50 2
  ix.take 8 = [235,252,189,200,118,201,5,252] ∧ ix.length = 52 ∧
    word st 42 = rev ∧ byte st 50 = 0 ∧ feed ≠ 0 ∧ mm ≤ im ∧ im ≤ 10000 ∧ mm < 10000 ∧
    ∃ x : UInt64, x.toNat = rev.toNat + 1 ∧
      z = ([g,p,d,{m with data := put m.data 47 (asBytes feed ++ encode 2 im ++ encode 2 mm)},
        {st with data := write64 st.data 42 x}],[])

def Maintenance (e : Env) (ix : Bytes) (g p d m st a : Raw) (z : Result) : Prop :=
  let rev := UInt64.ofNat (read ix 8 8)
  let bps := read ix 16 2
  ix.take 8 = [82,251,31,123,11,149,198,159] ∧ ix.length = 18 ∧
  Record e a [[114,105,115,107,95,115,110,97,112],field d 10 2,field m 42 4]
    243 [130,126,177,0,82,121,170,13] ∧
  key a 11 = d.account.key ∧ key a 43 = m.account.key ∧ field a 75 4 = field m 42 4 ∧
  byte a 242 ≤ 1 ∧ a.account.writable ∧
  byte st 50 = 2 ∧ word st 42 = rev ∧ word a 169 = rev ∧
  read a.data 177 2 = read m.data 79 2 ∧ read a.data 179 2 = read m.data 81 2 ∧
  0 < word a 230 ∧ byte a 213 = 0 ∧ bps ≠ read m.data 81 2 ∧
  bps < 10000 ∧ bps ≤ read m.data 79 2 ∧
  ∃ x y : UInt64, x.toNat = rev.toNat + 1 ∧ y.toNat = (word a 230).toNat + 1 ∧
    z = ([g,p,d,{m with data := put m.data 81 (encode 2 bps)}, {st with data := write64 st.data 42 x},
      {a with data := write64 (put (write64 a.data 169 x) 179 (encode 2 bps)) 230 y}],
      [notify e.clock.slot m rev x y bps])

def Contract (e : Env) (ix : Bytes) (xs : List Raw) (z : Result) : Prop :=
  match xs with
  | [g,p,d,r] => Root e g p d ∧ RoleChange e ix g p d r z
  | [g,p,d,m,st] => Root e g p d ∧ Pair e d m st ∧
      (StatusChange ix g p d m st z ∨ Configure ix g p d m st z)
  | [g,p,d,m,st,a] => Root e g p d ∧ Pair e d m st ∧ Maintenance e ix g p d m st a z
  | _ => False

theorem changeRole (e : Env) (ix : Bytes) (g p d r : Raw) (z : Result) :
    dispatch e ix [g,p,d,r] = some z ↔ Contract e ix [g,p,d,r] z := by
  simp [dispatch,Option.bind_eq_some_iff,OwnerContract.guarded,renewal]
  simp [Contract,RoleChange,Root,role,authority,domain,record_iff]
  grind

theorem changeTerms (e : Env) (ix : Bytes) (g p d m st : Raw) (z : Result) :
    dispatch e ix [g,p,d,m,st] = some z ↔ Contract e ix [g,p,d,m,st] z := by
  simp [dispatch,Option.bind_eq_some_iff,OwnerContract.guarded]
  simp [Contract,StatusChange,Configure,Root,Pair,market,state,authority,domain,record_iff]
  split
  · simp [Option.bind_eq_some_iff,statusChange]
    grind
  · split
    · simp [Option.bind_eq_some_iff,Prod.exists,configuration]
      grind
    · grind

theorem changeMaintenance (e : Env) (ix : Bytes) (g p d m st a : Raw) (z : Result) :
    dispatch e ix [g,p,d,m,st,a] = some z ↔ Contract e ix [g,p,d,m,st,a] z := by
  simp [dispatch,Option.bind_eq_some_iff,OwnerContract.guarded,maintenance]
  simp [Contract,Maintenance,Root,Pair,risk,market,state,authority,domain,record_iff]
  grind

theorem all (e : Env) (ix : Bytes) (xs : List Raw) (z : Result) :
    dispatch e ix xs = some z ↔ Contract e ix xs z := by
  rcases xs with _|⟨g,_|⟨p,_|⟨d,_|⟨m,_|⟨st,_|⟨a,_|⟨b,tail⟩⟩⟩⟩⟩⟩⟩
  · simp [dispatch,Contract]
  · simp [dispatch,Contract]
  · simp [dispatch,Contract]
  · simp [dispatch,Contract]
  · exact changeRole _ _ _ _ _ _ _
  · exact changeTerms _ _ _ _ _ _ _ _
  · exact changeMaintenance _ _ _ _ _ _ _ _ _
  · simp [dispatch,Contract]

theorem committed (i : Engine.Inputs) (ix : Bytes) (xs : List Raw) (z : Result) (op : Engine.Entry)
    (found : Engine.lookup ix = some op) (family : op.family = .governance) :
    Engine.dispatch i ix xs = ⟨true,z.1,z.2,none⟩ ↔ Contract i.env (GovernArgs.arguments ix) xs z := by
  rw [← all]
  simp only [Engine.dispatch,found,Engine.run,family]
  cases h : dispatch i.env (GovernArgs.arguments ix) xs <;> simp [Engine.finish,Engine.stop]
  grind

theorem refused (i : Engine.Inputs) (ix : Bytes) (xs : List Raw) (op : Engine.Entry)
    (found : Engine.lookup ix = some op) (family : op.family = .governance) :
    Engine.dispatch i ix xs = Engine.stop xs ↔ ¬ ∃ z, Contract i.env (GovernArgs.arguments ix) xs z := by
  simp only [← all,Engine.dispatch,found,Engine.run,family]
  cases h : dispatch i.env (GovernArgs.arguments ix) xs <;> simp [Engine.finish,Engine.stop]

end Venue.GovernContract
