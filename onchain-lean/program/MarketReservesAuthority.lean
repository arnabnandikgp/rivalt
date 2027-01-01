import MarketReservesParents
import BankActiveQuiet

namespace Program.MarketReservesAuthority
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MarketReservesRule (Bundle Bumps)
open MarketReservesWire (Slots slots)
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (asBytes)
variable {s t u v w : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {b : Bundle}
    {rt : StartRule.Runtime} {rest : List Row} {q : Slots} {k : Bumps}
open MarketReservesWire (resolve)
open MarketReservesFind (Lookup)
open MarketReservesStage (buffer)
open MarketReservesRule (authSeeds)
open MarketReservesSpace (Layout)
open BankSetupSearch (base Scratch)
open OwnerScratch (Below writePair writeWord)
open GovernInput (Frame)
variable {a : Ptr} {ab : UInt8}

abbrev Located (q : Slots) (a : Ptr) :=
  (q.g+ABI.accLamportsOffset).toNat+8 ≤ (keyPtr a).toNat ∧
    (keyPtr a).toNat+32 ≤ (ownerPtr q.vault).toNat

theorem located (h : BankObserved.Input s p xs len) (many : 12 ≤ xs.length)
    (lay : Layout (slots p xs len) b) (first : (BankTable.descriptor xs 0).isDup = false) :
    Located (slots p xs len) (resolve s (slots p xs len)) := by
  have pos (i : Nat) (l : 0 < i) (r : i ≤ 5) :
      Located (slots p xs len) (accPtr p xs i) := by
    have x := BankFundSpace.prior h l (by omega) first
    have y := BankFundSpace.monotone h (i:=i) (j:=6) (by omega) (by omega)
    have coin := lay.coin
    have endAt := lay.vault.owner
    have pad := lay.vault.pad
    simp only [slots] at coin endAt pad
    have key : (keyPtr (accPtr p xs i)).toNat = (accPtr p xs i).toNat+8 :=
      u64_add_ofNat_toNat_noWrap (k:=8) (by omega)
    simp only [Located,slots]
    constructor <;> omega
  unfold resolve
  dsimp only
  split
  · exact pos 1 (by decide) (by decide)
  split
  · exact pos 2 (by decide) (by decide)
  split
  · exact pos 3 (by decide) (by decide)
  split
  · exact pos 4 (by decide) (by decide)
  · exact pos 5 (by decide) (by decide)

def args (s : SvmState) (q : Slots) :=
  buffer s q.market 0x687475615f736e69 8 0 0 false

theorem scratch (room : 160 ≤ s.stackSp.toNat) (q : Slots) :
    Scratch s (args s q) := by
  have top := BankSetupSearch.level room
  have start : Below s {s with stackSp := base s} (base s) := ⟨rfl,fun _ _ => rfl⟩
  have tag := writeWord start 145 0x687475615f736e69 (by change (base s).toNat+145+8 ≤ _;omega)
  have high := RegisterLookup.writeFour tag 153 0x74 (by change (base s).toNat+153+4 ≤ _;omega)
  have x := writePair high 0 (base s+145) 8 (by change (base s).toNat+0+16 ≤ _;omega)
  have y := writePair x 16 (dataPtr q.market+42) 4 (by change (base s).toNat+16+16 ≤ _;omega)
  exact ⟨room,writePair y 32 0 0 (by change (base s).toNat+32+16 ≤ _;omega),rfl⟩

abbrev Response (s : SvmState) (q : Slots) (rt : StartRule.Runtime) (b : Bundle) :=
  rt.find (authSeeds b) = CreateFind.result (base s) (CreateSingle.search (args s q) (base s) 2 q.pid)

abbrev authority (q : Slots) (a : Ptr) := MarketReserves.authority q.market a q.pid

theorem issue (s : SvmState) (q : Slots) (a : Ptr) :
    authority q a s = MakerInit.derive a q.pid (base s) 2 (args s q) := rfl

variable (h : Lookup s (args s q) a q.pid 2 rt b.auth (authSeeds b))
include h

theorem applied (ok : authority q a s = .ok ab t) :
    rt.find (authSeeds b) = some (b.auth.raw.account.key,ab) ∧ Frame s t 160 := by
  rw [issue] at ok
  obtain ⟨hit,u,search,rfl⟩ := (MarketReservesFind.derived h).mp ok
  have top := BankSetupSearch.level h.scratch.room
  have frame := (BankSetupSearch.preserved h.scratch search).1
  have first := writePair frame (2*16) (base s+144) 1 (by change (base s).toNat+32+16 ≤ _;omega)
  have second := writePair first 96 (base s) (2+1) (by change (base s).toNat+96+16 ≤ _;omega)
  have silent : observed (CreateSingle.search (args s q) (base s) 2 q.pid) = traceOf (args s q) :=
    BankActiveQuiet.search _ _ _ _ _ _
  rw [search] at silent
  exact ⟨hit,by rw [show (CreateFind.finish u (base s) 2).stackSp = base s from second.sp];exact top,
    second.keep,silent⟩

theorem possible (hit : rt.find (authSeeds b) = some (b.auth.raw.account.key,ab)) :
    ∃ t, authority q a s = .ok ab t := by
  simp only [issue]
  exact MarketReservesFind.found h hit

end Program.MarketReservesAuthority
