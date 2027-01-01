import LaneCashWriteSet
import BankCashImage

namespace Program.LaneCashReadback
open LeanSVM LeanSVM.Verify Venue Wire CashWire CashAccounts OwnerImage OwnerEvents
open LaneCashWire (Accounts Request)
open LaneCashPlan (Plan)
open LaneCashHost (placement)
open Governance (Env)
open CollectPoolLocator (Sized Data)
open BankWithdrawalTable (tailRows segment)
open BankWithdrawalLayout (zone)
open BankWithdrawalIndex (ptr)
open LaneCashSerial (Input table)
open LaneCashGeometry (sizes)
open LaneCashSerialInput (data)
open LaneCashMetadata (header)
variable {s u : SvmState} {m : Ptr} {a : Accounts} {rows : List Raw} {e : Env} {plan : Plan}
    {req : Request} {out : Venue.Tick.Change} {p len : Ptr} {xs : List SerializedAccSpec}
    {keys : Nat → Key} {i n : Nat} {h : Input s p len xs keys} {x y : Raw}

theorem overwrite (fields : header y = header x) : {x with data := y.data} = y := by
  cases x
  cases y
  simp only [header,Raw.mk.injEq] at fields
  simp only [Raw.mk.injEq]
  grind only

theorem segmentRead (h : Input s p len xs keys) (lo : 9 ≤ i) (hi : i+n ≤ xs.length)
    (names : rows.map header = (segment s p xs i n).map header)
    (sizes : Sized (zone (table h) keys) rows) (bytes : Data (zone (table h) keys) u rows) :
    segment u p xs i n = rows := by
  induction n generalizing i rows with
  | zero =>
    simp [segment] at names ⊢
    exact names
  | succ n ih =>
    simp only [segment,List.range'_succ,List.map_cons] at names ⊢
    cases rows with
    | nil => contradiction
    | cons y ys =>
      rw [List.map_cons,List.cons.injEq] at names
      obtain ⟨fields,rest⟩ := names
      have key : y.account.key = (BankTable.record s p xs i).account.key :=
        congrArg (fun x => x.account.key) fields
      have len := sizes y (List.mem_cons_self ..)
      have im := bytes y (List.mem_cons_self ..)
      obtain ⟨ptr,size⟩ := BankWithdrawalLayout.identity (table h) h.canonical lo (by omega)
      rw [key,ptr] at im
      rw [key,size,BankTable.size] at len
      have done := BankCashImage.updated (s:=s) im len.symm
      rw [done.trans (overwrite fields)]
      exact congrArg (List.cons y) (ih (i:=i+1) (by omega)
        (by omega) rest (fun x hx => sizes x (List.mem_cons_of_mem _ hx))
        (fun x hx => bytes x (List.mem_cons_of_mem _ hx)))

theorem readTail (h : Input s p len xs keys)
    (ok : LaneCashPlan.plan e a (tailRows s p xs) req = some plan)
    (placed : placement e a (tailRows s p xs) plan = some out)
    (sz : Sized (zone (table h) keys) out.pages)
    (bytes : Data (zone (table h) keys) u out.pages) :
    tailRows u p xs = out.pages := by
  have many := h.enough
  have unique := BankWithdrawalTable.nodup (s:=s) (p:=p) (i:=9) (m:=xs.length-9)
    h.witness h.canonical (by omega)
  exact segmentRead h (i:=9) (n:=xs.length-9) (by decide) (by omega)
    (LaneCashMetadata.pages unique ok placed) sz bytes

end Program.LaneCashReadback
