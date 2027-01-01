import BackstopRegisterInput
import MarketReservesFind

namespace Program.BackstopRegisterStage
open LeanSVM LeanSVM.Verify Venue Wire CashWire OwnerImage OwnerEvents
open CashAccounts hiding Runtime
open OrderRule (Row)
open StartRule (Runtime)
open BackstopRegisterRule
variable {s t u v w : SvmState} {p len pid ix tag size : Ptr} {xs : List SerializedAccSpec}
    {rt : Runtime} {msg : Bytes} {rows rest out : List Row} {f : Fixed} {k : Bumps}
open BackstopRegisterWire (Slots slots)
open AccountView (keyPtr ownerPtr dataPtr)
variable {q : Slots}
open MarketReservesRule (price)
open MarketReservesPay (Valid Allocated)
open MarketReservesFind (Service Permit)
open OwnerScratch (pair)
open BankSetupSearch (base)

inductive Kind where
  | root | pos | cap

def dst (q : Slots) : Kind → Ptr
  | .root => q.root
  | .pos => q.pos
  | .cap => q.cap

def row (f : Fixed) : Kind → Row
  | .root => f.root
  | .pos => f.pos
  | .cap => f.cap

def space : Kind → Ptr
  | .root => 1698
  | .pos => 157
  | .cap => 127

def count : Kind → Ptr
  | .pos => 4
  | _ => 3

def seeds (f : Fixed) (msg : Bytes) : Kind → List Bytes
  | .root => rootSeeds f msg
  | .pos => positionSeeds f
  | .cap => capSeeds f

def opened (q : Slots) : Kind → SolanaM UInt8
  | .root => BackstopRegister.margin q.o q.root q.sys q.pid q.ix
  | .pos => BackstopRegister.position q.o q.pos q.sys q.pid q.root q.m
  | .cap => BackstopRegister.capacity q.o q.cap q.sys q.pid q.root q.m

def args (s : SvmState) (q : Slots) (j : Kind) : SvmState :=
  let buf := base s
  let t := {s with stackSp := buf}
  let encodeArgs (u : SvmState) (n key data : Ptr) :=
    let w := pair u buf 0 (buf+145) n
    let x := pair w buf 16 key 32
    pair x buf 32 data 4
  match j with
  | .root => encodeArgs (t.writeU64 (buf+145) 0x6e696772616d) 6 (keyPtr q.o) (q.ix+8)
  | .pos => pair (encodeArgs (t.writeU64 (buf+145) 0x6f7369) 3
      (keyPtr q.root) (dataPtr q.m+42)) buf 48 (buf+148) 2
  | .cap =>
    let u := (t.writeU64 (buf+145) 0x706f74736b636162).writeU32 (buf+153) 0x7061635f
    encodeArgs u 12 (keyPtr q.root) (dataPtr q.m+42)

variable {j : Kind} {n : UInt8}

theorem issue (s : SvmState) (q : Slots) (j : Kind) :
    opened q j s = MarketReserves.allocate q.o (dst q j) q.sys q.pid q.pid
      (space j) (base s) (count j) (args s q j) := by cases j <;> rfl

abbrev Lookup (s : SvmState) (q : Slots) (rt : Runtime) (msg : Bytes) (f : Fixed) (j : Kind) :=
  Service s (args s q j) q.o (dst q j) q.sys q.pid q.pid (space j) (count j)
    rt f.o (row f j) f.sys rt.env.program (seeds f msg j)

abbrev Conditions (s : SvmState) (q : Slots) (rt : Runtime) (msg : Bytes) (f : Fixed)
    (j : Kind) (n : UInt8) :=
  Permit s q.o (space j) rt (row f j) (seeds f msg j) n

abbrev Result (s t : SvmState) (q : Slots) (rt : Runtime) (f : Fixed) (j : Kind) :=
  Allocated s t q.o (dst q j) q.pid (space j) rt f.o (row f j) rt.env.program

theorem paid (x : Result s t q rt f j) (h : Conditions s q rt msg f j n) :
    CreateBank.funds t q.o = CreateBank.funds s q.o - price rt (row f j) (space j).toNat ∧
      CreateBank.funds t (dst q j) = price rt (row f j) (space j).toNat + (row f j).funds.toNat :=
  ⟨(PrefundBank.balances x.1 h.2.2).1,(PrefundBank.balances x.1 h.2.2).2.1⟩

variable (svc : Lookup s q rt msg f j) (ok : Valid f.o f.sys)
include svc ok

theorem applied (step : opened q j s = .ok n t) :
    Conditions s q rt msg f j n ∧ Result s t q rt f j := by
  rw [issue] at step
  exact MarketReservesFind.applied svc ok step

theorem possible (h : Conditions s q rt msg f j n) :
    ∃ t, opened q j s = .ok n t := by
  simp only [issue]
  exact MarketReservesFind.possible svc ok h

end Program.BackstopRegisterStage
