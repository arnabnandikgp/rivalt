import MarketReservesFind
import MarketReservesWire

namespace Program.MarketReservesStage
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MarketReservesRule (Bundle price vacant)
open MarketReservesWire (Slots)
open MarketReservesPay (Valid Allocated)
open MarketReservesFind (Service Permit)
open OrderRule (Row)
open OwnerScratch (pair)
open BankSetupSearch (base)
open AccountView (dataPtr keyPtr)
variable {s t : SvmState} {q : Slots} {rt : StartRule.Runtime} {b : Bundle}
    {k : UInt8} {auth : Ptr}

inductive Kind where
  | vault | insurance | fees | pool

def dst (q : Slots) : Kind → Ptr
  | .vault => q.vault
  | .insurance => q.ins
  | .fees => q.fees
  | .pool => q.pool

def row (b : Bundle) : Kind → Row
  | .vault => b.vault
  | .insurance => b.ins
  | .fees => b.fees
  | .pool => b.pool

def space : Kind → Ptr
  | .vault => 165
  | .insurance => 92
  | .fees => 69
  | .pool => 88

def owner (q : Slots) : Kind → Ptr
  | .vault => keyPtr q.token
  | _ => q.pid

def id (rt : StartRule.Runtime) : Kind → Key
  | .vault => CreateDomainToken.classic
  | _ => rt.env.program

def count : Kind → Ptr
  | .insurance => 2
  | _ => 3

def seeds (b : Bundle) : Kind → List Bytes
  | .vault => MarketReservesRule.vaultSeeds b
  | .insurance => MarketReservesRule.insSeeds b
  | .fees => MarketReservesRule.feeSeeds b
  | .pool => MarketReservesRule.poolSeeds b

def opened (q : Slots) : Kind → SolanaM UInt8
  | .vault => MarketReserves.vaultAccount q.g q.market q.mint q.vault q.token q.sys q.pid
  | .insurance => MarketReserves.insOpen q.g q.market q.ins q.sys q.pid
  | .fees => MarketReserves.feeOpen q.g q.market q.fees q.sys q.pid
  | .pool => MarketReserves.poolOpen q.g q.market q.pool q.sys q.pid

def buffer (s : SvmState) (market tag width more n : Ptr) (lane : Bool) :=
  let buf := base s
  let t := {s with stackSp := buf}
  let u := t.writeU64 (buf+145) tag
  let v := if lane then u.writeU64 (buf+80) 0 else u.writeU32 (buf+153) 0x74
  let w := pair v buf 0 (buf+145) width
  let x := pair w buf 16 (dataPtr market+42) 4
  pair x buf 32 more n

def args (s : SvmState) (q : Slots) : Kind → SvmState
  | .vault => buffer s q.market 0x6c7561765f736e69 9 (keyPtr q.mint) 32 false
  | .insurance => buffer s q.market 0x736e69 3 0 0 false
  | .fees => buffer s q.market 0x656566 3 (base s+80) 2 true
  | .pool => buffer s q.market 0x656c74746573 6 (base s+80) 2 true

variable {j : Kind}

theorem issue (s : SvmState) (q : Slots) (j : Kind) :
    opened q j s = MarketReserves.allocate q.g (dst q j) q.sys q.pid (owner q j)
      (space j) (base s) (count j) (args s q j) := by cases j <;> rfl

abbrev Runtime (s : SvmState) (q : Slots) (rt : StartRule.Runtime) (b : Bundle) (j : Kind) :=
  Service s (args s q j) q.g (dst q j) q.sys q.pid (owner q j) (space j) (count j)
    rt b.g (row b j) b.sys (id rt j) (seeds b j)

abbrev Conditions (s : SvmState) (q : Slots) (rt : StartRule.Runtime) (b : Bundle)
    (j : Kind) (k : UInt8) :=
  Permit s q.g (space j) rt (row b j) (seeds b j) k

abbrev Result (s t : SvmState) (q : Slots) (rt : StartRule.Runtime) (b : Bundle) (j : Kind) :=
  Allocated s t q.g (dst q j) (owner q j) (space j) rt b.g (row b j) (id rt j)

theorem paid (x : Result s t q rt b j) (h : Conditions s q rt b j k) :
    CreateBank.funds t q.g = CreateBank.funds s q.g - price rt (row b j) (space j).toNat ∧
      CreateBank.funds t (dst q j) = price rt (row b j) (space j).toNat + (row b j).funds.toNat :=
  ⟨(PrefundBank.balances x.1 h.2.2).1,(PrefundBank.balances x.1 h.2.2).2.1⟩

variable (svc : Runtime s q rt b j) (ok : Valid b.g b.sys)
include svc ok

theorem applied (step : opened q j s = .ok k t) :
    Conditions s q rt b j k ∧ Result s t q rt b j := by
  rw [issue] at step
  exact MarketReservesFind.applied svc ok step

theorem possible (h : Conditions s q rt b j k) :
    ∃ t, opened q j s = .ok k t := by
  simp only [issue]
  exact MarketReservesFind.possible svc ok h

end Program.MarketReservesStage
