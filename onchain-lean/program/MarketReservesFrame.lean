import MarketReservesSpace
import MarketReservesFunds

namespace Program.MarketReservesFrame
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open MarketReservesRule (Bundle Bumps)
open MarketReservesWire (Slots slots)
open OrderRule (Row)
open AccountView (keyPtr ownerPtr dataPtr)
open Governance (asBytes)
variable {s t u v w : SvmState} {p len : Ptr} {xs : List SerializedAccSpec} {b : Bundle}
    {rt : StartRule.Runtime} {rest : List Row} {q : Slots} {k : Bumps}
open MarketReservesSpace (Zone)
open BankSetupMap (Call)
open CreateBank (funds)
open FundChunk (Chunk)
variable {g d y z : Ptr} {lo hi n m x : Nat} {key : Key} {bytes payload : Bytes}

/-- A half-open memory interval is preserved. At each CPI it can end
at the new destination. Earlier initialized rows survive later CPIs. -/
def Window (s t : SvmState) (lo hi : Nat) :=
  ∀ j : Ptr, lo ≤ j.toNat → j.toNat < hi → t.mem j = s.mem j

theorem Window.join (a : Window s t lo hi) (b : Window t u lo hi) :
    Window s u lo hi := fun j ge lt => (b j ge lt).trans (a j ge lt)

theorem Window.bytesAt (a : Window s t lo hi) (im : BytesAt s p bytes)
    (l : lo ≤ p.toNat) (r : p.toNat+bytes.length ≤ hi) : BytesAt t p bytes :=
  BankFundMeta.keep im (fun _ ge lt => a _ (by omega) (by omega))

theorem Window.word (a : Window s t lo hi) (l : lo ≤ p.toNat) (r : p.toNat+8 ≤ hi)
    (endAt : hi ≤ 2^64) : t.readU64 p = s.readU64 p :=
  MemBytes.readU64_of_mem_eq (by omega) (fun _ ge lt => a _ (by omega) (by omega))

theorem Window.call {space : Ptr} (c : Call s t g d space)
    (low : s.stackSp.toNat ≤ lo) (coin : (g+ABI.accLamportsOffset).toNat+8 ≤ lo)
    (high : hi ≤ (ownerPtr d).toNat) : Window s t lo hi :=
  fun _ ge lt => c.keep _ (by omega) (by unfold BankSetupMap.Outside inSpanNat;constructor <;> omega)

theorem Window.chunk (c : Chunk s t p n payload)
    (apart : hi ≤ p.toNat ∨ p.toNat+n ≤ lo) : Window s t lo hi :=
  fun _ ge lt => c.frame _ (by unfold inSpanNat;omega)

theorem Window.stack (fr : GovernInput.Frame s t n) (low : s.stackSp.toNat ≤ lo) :
    Window s t lo hi := fun _ ge _ => fr.keep _ (by omega)

structure Record (s : SvmState) (d : Ptr) (key : Key) (n x : Nat) (bytes : Bytes) : Prop where
  balance : funds s d = x
  owner : BytesAt s (ownerPtr d) (asBytes key)
  size : s.readU64 (d+ABI.accDataLenOffset) = UInt64.ofNat n
  payload : BytesAt s (dataPtr d) bytes
  length : bytes.length = n

theorem Record.allocated {pid size : Ptr} {payer : Key} {cash : Nat}
    (a : CreateBank.Allocated t g d pid size payer key cash x) :
    Record t d key size.toNat x (Creation.zeros size.toNat) :=
  ⟨a.credit,a.owner.bytes,by rw [a.length,UInt64.ofNat_toNat],a.zero,by simp [Creation.zeros]⟩

theorem Record.shift (a : Record s d key n x bytes) (z : Zone d) (w : Window s t lo hi)
    (left : lo ≤ d.toNat+40) (right : d.toNat+88+n ≤ hi) (top : hi ≤ 2^64) :
    Record t d key n x bytes := by
  obtain ⟨_,_,ow,coin,len,data,_⟩ := z
  exact ⟨(congrArg UInt64.toNat (w.word (p:=d+ABI.accLamportsOffset) (by omega) (by omega) top)).trans a.balance,
    w.bytesAt a.owner (by omega) (by rw [asBytes,width];omega),
    (w.word (by omega) (by omega) top).trans a.size,
    w.bytesAt a.payload (by omega) (by rw [a.length];omega),a.length⟩

theorem Record.write (a : Record s d key n x bytes) (z : Zone d)
    (c : Chunk s t (dataPtr d) n payload) : Record t d key n x payload := by
  obtain ⟨_,_,ow,coin,len,data,pad⟩ := z
  have w := Window.chunk (lo:=d.toNat+40) (hi:=d.toNat+88) c (.inl (by omega))
  exact ⟨(congrArg UInt64.toNat (w.word (p:=d+ABI.accLamportsOffset) (by omega) (by omega) (by omega))).trans a.balance,
    w.bytesAt a.owner (by omega) (by rw [asBytes,width];omega),
    (w.word (by omega) (by omega) (by omega)).trans a.size,c.write.data,c.len⟩

end Program.MarketReservesFrame
